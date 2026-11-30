import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/providers/assistant_provider.dart';
import '../features/search/controllers/conversation_search_controller.dart';
import '../features/search/widgets/conversation_search_list.dart';
import '../icons/lucide_adapter.dart';
import '../l10n/app_localizations.dart';
import '../shared/widgets/plain_text_input.dart';
import '../shared/widgets/sliding_segmented_tabs.dart';
import '../theme/app_semantic_colors.dart';

class _SearchPanelRoute extends RawDialogRoute<ConversationSearchTarget> {
  _SearchPanelRoute(BuildContext context)
    : _leave = handoffDuration(context, 120),
      super(
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: Colors.black.withValues(alpha: .32),
        transitionDuration: handoffDuration(context, 180),
        pageBuilder: (_, _, _) => const _ConversationSearchPanel(),
        transitionBuilder: (context, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
            reverseCurve: Curves.easeIn,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween(begin: .97, end: 1.0).animate(curved),
              alignment: Alignment.topCenter,
              child: child,
            ),
          );
        },
      );

  final Duration _leave;

  @override
  Duration get reverseTransitionDuration => _leave;
}

/// Topic and message search as a centred panel driven from the keyboard.
Future<ConversationSearchTarget?> showConversationSearchDialog(
  BuildContext context,
) =>
    Navigator.of(context, rootNavigator: true).push(_SearchPanelRoute(context));

class _ConversationSearchPanel extends StatefulWidget {
  const _ConversationSearchPanel();

  @override
  State<_ConversationSearchPanel> createState() =>
      _ConversationSearchPanelState();
}

class _ConversationSearchPanelState extends State<_ConversationSearchPanel> {
  late final _search = context.read<ConversationSearchController>();
  late final _text = TextEditingController(text: _search.query);
  final _focus = FocusNode();
  final _list = GlobalKey<ConversationSearchListState>();

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
    _text.addListener(() => _search.setQuery(_text.text));
    // The conversations may have changed since the query was last run.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _search.refresh();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open(ConversationSearchTarget target) {
    _search.rememberQuery();
    Navigator.of(context).pop(target);
  }

  void _pickQuery(String query) {
    _text.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
    _focus.requestFocus();
  }

  void _toggleScope() => _search.setScope(
    _search.scope == ConversationSearchScope.all
        ? ConversationSearchScope.assistant
        : ConversationSearchScope.all,
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final assistants = context.watch<AssistantProvider>();
    final scoped = assistants.assistants.length > 1;
    final size = MediaQuery.sizeOf(context);
    // A narrow window gives the field the whole row.
    final narrow = size.width < 600;
    final scope = !scoped
        ? null
        : ListenableBuilder(
            listenable: _search,
            builder: (context, _) => SlidingSegmentedTabs(
              height: 32,
              compact: true,
              tabs: [
                SegmentedTab(
                  label:
                      assistants.currentAssistant?.name ??
                      l10n.homePageDefaultAssistant,
                ),
                SegmentedTab(label: l10n.conversationSearchScopeAll),
              ],
              index: _search.scope.index,
              onChanged: (index) {
                _search.setScope(ConversationSearchScope.values[index]);
                _focus.requestFocus();
              },
            ),
          );
    final hairline = Divider(
      height: 1,
      thickness: 0,
      indent: 18,
      endIndent: 18,
      color: context.appColors.hairline,
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) _search.clear();
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            (size.height * .12).clamp(48, 120),
            24,
            24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x38000000),
                    blurRadius: 80,
                    offset: Offset(0, 24),
                  ),
                ],
              ),
              child: Material(
                color: context.overlaySurface,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                        _list.currentState?.moveSelection(1),
                    const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                        _list.currentState?.moveSelection(-1),
                    if (scoped)
                      const SingleActivator(LogicalKeyboardKey.tab):
                          _toggleScope,
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: 56,
                        child: Row(
                          children: [
                            const SizedBox(width: 18),
                            Icon(
                              Lucide.Search,
                              size: 18,
                              color: cs.onSurface.withValues(alpha: .46),
                            ),
                            Expanded(
                              child: PlainTextInput(
                                controller: _text,
                                focusNode: _focus,
                                autofocus: true,
                                placeholder: l10n.conversationSearchHint,
                                textInputAction: TextInputAction.search,
                                onSubmitted: (_) {
                                  _list.currentState?.activateSelection();
                                  _focus.requestFocus();
                                },
                                style: TextStyle(
                                  color: cs.onSurface,
                                  fontSize: 16,
                                ),
                                placeholderStyle: TextStyle(
                                  color: cs.onSurface.withValues(alpha: .46),
                                  fontSize: 16,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                            ),
                            if (scope != null && !narrow)
                              SizedBox(width: 200, child: scope),
                            const SizedBox(width: 12),
                          ],
                        ),
                      ),
                      if (scope != null && narrow)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                          child: scope,
                        ),
                      hairline,
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: (size.height * .6).clamp(200, 500),
                          ),
                          child: AnimatedSize(
                            duration: handoffDuration(context, 180),
                            curve: handoffCurve,
                            alignment: Alignment.topCenter,
                            child: ConversationSearchList(
                              key: _list,
                              controller: _search,
                              dense: true,
                              onOpen: _open,
                              onPickQuery: _pickQuery,
                            ),
                          ),
                        ),
                      ),
                      hairline,
                      _Footer(search: _search, scoped: scoped, keys: !narrow),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.search,
    required this.scoped,
    required this.keys,
  });

  final ConversationSearchController search;
  final bool scoped;

  /// Whether there is room for the keyboard hints beside the summary.
  final bool keys;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final style = TextStyle(
      fontSize: 12,
      color: cs.onSurface.withValues(alpha: .46),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final keyColor = cs.onSurface.withValues(alpha: .66);
    Widget hint(List<Object> keys, String label) => Padding(
      padding: const EdgeInsetsDirectional.only(start: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final key in keys)
            Container(
              height: 18,
              constraints: const BoxConstraints(minWidth: 18),
              margin: const EdgeInsetsDirectional.only(end: 4),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.appColors.surfaceFill,
                borderRadius: BorderRadius.circular(5),
              ),
              // Arrow and return glyphs are missing from some system fonts.
              child: switch (key) {
                final IconData icon => Icon(icon, size: 11, color: keyColor),
                _ => Text(
                  '$key',
                  style: TextStyle(fontSize: 11, height: 1, color: keyColor),
                ),
              },
            ),
          Text(label, style: style),
        ],
      ),
    );
    return SizedBox(
      height: 38,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: search,
                builder: (context, _) => Text(
                  search.hasQuery && search.settled
                      ? l10n.conversationSearchSummary(
                          search.topics.length,
                          search.truncated
                              ? '${search.messageCount}+'
                              : '${search.messageCount}',
                        )
                      : '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
            if (keys) ...[
              hint(const [
                Lucide.ArrowUp,
                Lucide.ArrowDown,
              ], l10n.conversationSearchKeySelect),
              hint(const [
                Lucide.CornerDownLeft,
              ], l10n.conversationSearchKeyOpen),
              if (scoped) hint(const ['Tab'], l10n.conversationSearchKeyScope),
              hint(const ['Esc'], l10n.conversationSearchKeyClose),
            ],
          ],
        ),
      ),
    );
  }
}
