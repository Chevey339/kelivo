import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../core/database/message_favorites_repository.dart';
import '../core/providers/message_favorites_provider.dart';
import '../features/favorites/widgets/favorite_star_icon.dart';
import '../features/favorites/widgets/message_favorites_list.dart';
import '../icons/lucide_adapter.dart';
import '../l10n/app_localizations.dart';
import '../shared/widgets/ios_tactile.dart';
import '../shared/widgets/keyboard_shortcut_hint.dart';
import '../shared/widgets/sliding_segmented_tabs.dart';
import '../theme/app_font_weights.dart';
import '../theme/app_semantic_colors.dart';

class _FavoritesPanelRoute extends RawDialogRoute<MessageFavorite> {
  _FavoritesPanelRoute(BuildContext context)
    : _leave = handoffDuration(context, 120),
      super(
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: Colors.black.withValues(alpha: .32),
        transitionDuration: handoffDuration(context, 180),
        pageBuilder: (_, _, _) => const _MessageFavoritesPanel(),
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

/// Starred replies as a centred panel driven from the keyboard, the same
/// shape as conversation search. Completes with the reply that was chosen.
Future<MessageFavorite?> showMessageFavoritesDialog(BuildContext context) =>
    Navigator.of(
      context,
      rootNavigator: true,
    ).push(_FavoritesPanelRoute(context));

class _MessageFavoritesPanel extends StatefulWidget {
  const _MessageFavoritesPanel();

  @override
  State<_MessageFavoritesPanel> createState() => _MessageFavoritesPanelState();
}

class _MessageFavoritesPanelState extends State<_MessageFavoritesPanel> {
  final _list = GlobalKey<MessageFavoritesListState>();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final size = MediaQuery.sizeOf(context);
    final count = context.select<MessageFavoritesProvider, int>(
      (favorites) => favorites.count,
    );
    final muted = cs.onSurface.withValues(alpha: .62);
    return Align(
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
                  const SingleActivator(LogicalKeyboardKey.enter): () =>
                      _list.currentState?.activateSelection(),
                  const SingleActivator(LogicalKeyboardKey.backspace): () =>
                      _list.currentState?.removeSelection(),
                  const SingleActivator(LogicalKeyboardKey.delete): () =>
                      _list.currentState?.removeSelection(),
                },
                child: Focus(
                  autofocus: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            const SizedBox(width: 20),
                            FavoriteStarIcon(
                              filled: true,
                              size: 18,
                              color: cs.primary,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              l10n.messageFavoritesTitle,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: AppFontWeights.semibold,
                                color: cs.onSurface,
                              ),
                            ),
                            if (count > 0) ...[
                              const SizedBox(width: 10),
                              Text(
                                l10n.messageFavoritesCount(count),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                            const Spacer(),
                            IosIconButton(
                              icon: Lucide.X,
                              size: 16,
                              minSize: 28,
                              padding: EdgeInsets.zero,
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).closeButtonTooltip,
                              onTap: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: (size.height * .6).clamp(200, 540),
                          ),
                          child: AnimatedSize(
                            duration: handoffDuration(context, 180),
                            curve: handoffCurve,
                            alignment: Alignment.topCenter,
                            child: MessageFavoritesList(
                              key: _list,
                              dense: true,
                              onOpen: (favorite) =>
                                  Navigator.of(context).pop(favorite),
                            ),
                          ),
                        ),
                      ),
                      // A narrow window has no room for the hints, and an
                      // empty panel has nothing for them to act on.
                      if (count > 0 && size.width >= 600)
                        SizedBox(
                          height: 40,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                KeyboardShortcutHint(const [
                                  Lucide.ArrowUp,
                                  Lucide.ArrowDown,
                                ], l10n.conversationSearchKeySelect),
                                KeyboardShortcutHint(const [
                                  Lucide.CornerDownLeft,
                                ], l10n.messageFavoritesKeyOpen),
                                KeyboardShortcutHint(const [
                                  LucideIcons.delete,
                                ], l10n.messageFavoriteRemove),
                                KeyboardShortcutHint(const [
                                  'Esc',
                                ], l10n.conversationSearchKeyClose),
                              ],
                            ),
                          ),
                        ),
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
