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
  return Navigator.of(context).push(
    PageRouteBuilder<ConversationSearchTarget>(
      transitionDuration: handoffDuration(context, 300),
      reverseTransitionDuration: handoffDuration(context, 220),
      // The page moves its own layers: the capsule flies, the rest fades.
      pageBuilder: (_, _, _) => const ConversationSearchPage(),
    ),
  );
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
  bool _opening = false;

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
    return Stack(
      children: [
        HeroMode(
          enabled: heroEnabled,
          child: ConversationSearchCapsule.hero(
            hint: hint,
            child: ConversationSearchCapsule(
              hint: hint,
              progress: 1,
              showHint: false,
            ),
          ),
        ),
        Positioned.fill(
          // The flying capsule draws the placeholder until it lands, where the
          // field's own placeholder sits on exactly the same pixels.
          child: AnimatedBuilder(
            animation: route,
            builder: (context, child) => Opacity(
              opacity: route.status == AnimationStatus.completed ? 1 : 0,
              child: child,
            ),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => PlainTextInput(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                placeholder: hint,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => focusNode.unfocus(),
                style: TextStyle(color: cs.onSurface, fontSize: 14),
                placeholderStyle: TextStyle(
                  color: cs.onSurface.withValues(alpha: .55),
                  fontSize: 14,
                ),
                padding: const EdgeInsetsDirectional.only(
                  start: conversationSearchTextInset,
                  end: 6,
                ),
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
  }
}
