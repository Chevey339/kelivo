import 'package:flutter/cupertino.dart' show CupertinoRouteTransitionMixin;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/assistant_provider.dart';
import '../../../desktop/conversation_search_dialog.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/plain_text_input.dart';
import '../../../shared/widgets/sliding_segmented_tabs.dart';
import '../controllers/conversation_search_controller.dart';
import '../widgets/conversation_search_capsule.dart';
import '../widgets/conversation_search_list.dart';

/// Opens topic and message search: a centred panel on desktop, a page
/// elsewhere. Completes with the chosen result, or null when dismissed.
Future<ConversationSearchTarget?> showConversationSearch(BuildContext context) {
  final desktop =
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;
  if (desktop) return showConversationSearchDialog(context);
  return Navigator.of(context).push(_ConversationSearchRoute(context));
}

class _ConversationSearchRoute
    extends PageRouteBuilder<ConversationSearchTarget> {
  _ConversationSearchRoute(BuildContext context)
    : super(
        transitionDuration: handoffDuration(context, 300),
        reverseTransitionDuration: handoffDuration(context, 220),
        pageBuilder: (_, _, _) => const ConversationSearchPage(),
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Theme.of(context).platform != TargetPlatform.iOS) return child;
    // Let Cupertino track and settle the edge swipe. A tap still uses just
    // the page's capsule flight and fade, with the drawer stationary beneath.
    final slide =
        popGestureInProgress && !MediaQuery.disableAnimationsOf(context);
    return CupertinoRouteTransitionMixin.buildPageTransitions(
      this,
      context,
      slide ? animation : kAlwaysCompleteAnimation,
      kAlwaysDismissedAnimation,
      child,
    );
  }
}

class ConversationSearchPage extends StatefulWidget {
  const ConversationSearchPage({super.key});

  @override
  State<ConversationSearchPage> createState() => _ConversationSearchPageState();
}

class _ConversationSearchPageState extends State<ConversationSearchPage> {
  late final _search = context.read<ConversationSearchController>();
  late final _text = TextEditingController(text: _search.query);
  final _focus = FocusNode();
  late final _backGesture = Navigator.of(context).userGestureInProgressNotifier;
  bool _restoreSearchFocus = false;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _text.text.length,
    );
    _text.addListener(() => _search.setQuery(_text.text));
    _backGesture.addListener(_handleBackGesture);
    // The conversations may have changed since the query was last run.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _search.refresh();
    });
  }

  void _handleBackGesture() {
    if (_backGesture.value) {
      _restoreSearchFocus = _focus.hasFocus;
    } else if (_restoreSearchFocus) {
      _restoreSearchFocus = false;
      // Navigator suspends focus while swiping. Wait until it re-enables the
      // route's focus scope before resuming an interrupted edit.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          _focus.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _backGesture.removeListener(_handleBackGesture);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _open(ConversationSearchTarget target) {
    _search.rememberQuery();
    // The drawer under this page closes as the result opens, so the capsule
    // has nowhere to fly back to.
    setState(() => _opening = true);
    Navigator.of(context).pop(target);
  }

  void _pickQuery(String query) {
    _text.value = TextEditingValue(
      text: query,
      selection: TextSelection.collapsed(offset: query.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final assistants = context.watch<AssistantProvider>();
    final route = ModalRoute.of(context)!.animation!;
    final backdrop = CurvedAnimation(
      parent: route,
      curve: const Interval(0, .5, curve: Curves.easeOut),
      reverseCurve: const Interval(0, .6, curve: Curves.easeIn),
    );
    final content = CurvedAnimation(
      parent: route,
      curve: const Interval(.27, 1, curve: Curves.easeOutCubic),
      reverseCurve: const Interval(.4, 1, curve: Curves.easeIn),
    );
    final rise = MediaQuery.disableAnimationsOf(context)
        ? const AlwaysStoppedAnimation(Offset.zero)
        : Tween(begin: const Offset(0, 12), end: Offset.zero).animate(content);

    return PopScope(
      // Leaving without a result is a cancel, however it was done.
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) _search.clear();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: backdrop,
              child: ColoredBox(color: cs.surface),
            ),
          ),
          Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SearchField(
                            controller: _text,
                            focusNode: _focus,
                            hint: l10n.conversationSearchHint,
                            route: route,
                            heroEnabled: !_opening,
                          ),
                        ),
                        FadeTransition(
                          opacity: content,
                          child: IosTextButton(
                            label: l10n.conversationSearchCancel,
                            fontSize: 15,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: FadeTransition(
                      opacity: content,
                      child: AnimatedBuilder(
                        animation: rise,
                        builder: (context, child) => Transform.translate(
                          offset: rise.value,
                          child: child,
                        ),
                        child: Column(
                          children: [
                            if (assistants.assistants.length > 1)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  0,
                                ),
                                child: ListenableBuilder(
                                  listenable: _search,
                                  builder: (context, _) => SlidingSegmentedTabs(
                                    tabs: [
                                      SegmentedTab(
                                        label:
                                            assistants.currentAssistant?.name ??
                                            l10n.homePageDefaultAssistant,
                                      ),
                                      SegmentedTab(
                                        label: l10n.conversationSearchScopeAll,
                                      ),
                                    ],
                                    index: _search.scope.index,
                                    onChanged: (index) => _search.setScope(
                                      ConversationSearchScope.values[index],
                                    ),
                                  ),
                                ),
                              ),
                            Expanded(
                              child: ConversationSearchList(
                                controller: _search,
                                onOpen: _open,
                                onPickQuery: _pickQuery,
                              ),
                            ),
                          ],
                        ),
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

/// The capsule that flew in from the sidebar, with the real field over it.
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.route,
    required this.heroEnabled,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final Animation<double> route;
  final bool heroEnabled;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final backGesture = Navigator.of(context).userGestureInProgressNotifier;
    final field = Stack(
      children: [
        HeroMode(
          enabled: heroEnabled,
          child: AnimatedBuilder(
            animation: route,
            builder: (context, _) => ConversationSearchCapsule(
              hint: hint,
              // On cancel the on-page Hero paints the hint until its flight
              // takes over and hides this capsule.
              showHint:
                  heroEnabled &&
                  !reduceMotion &&
                  route.status == AnimationStatus.reverse,
            ).asHero(context),
          ),
        ),
        Positioned.fill(
          // The Hero still draws the placeholder when a swipe reaches its
          // starting edge and the user hasn't lifted their finger.
          child: ListenableBuilder(
            listenable: Listenable.merge([route, backGesture]),
            builder: (context, child) {
              final visible =
                  reduceMotion || (route.isCompleted && !backGesture.value);
              return Opacity(opacity: visible ? 1 : 0, child: child);
            },
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => PlainTextInput(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                placeholder: hint,
                singleLinePlaceholder: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => focusNode.unfocus(),
                placeholderStyle: ConversationSearchCapsule.hintStyleOf(
                  context,
                ),
                padding: conversationSearchTextPadding,
                suffix: controller.text.isEmpty
                    ? null
                    : Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: IosIconButton(
                          icon: Lucide.CircleX,
                          size: 16,
                          padding: const EdgeInsets.all(4),
                          color: cs.onSurface.withValues(alpha: .46),
                          onTap: controller.clear,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
    return FadeTransition(
      opacity: reduceMotion ? route : kAlwaysCompleteAnimation,
      child: field,
    );
  }
}
