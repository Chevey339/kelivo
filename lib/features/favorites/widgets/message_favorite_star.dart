import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/message_favorites_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import 'favorite_star_icon.dart';

/// The star at the end of a reply's action row while that reply is starred.
///
/// It takes no room otherwise, so the actions before it never move, and it
/// leaves with the version it belongs to when another version is shown.
class MessageFavoriteStar extends StatelessWidget {
  const MessageFavoriteStar({
    super.key,
    required this.messageId,
    required this.onTap,
  });

  final String messageId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final starred = context.select<MessageFavoritesProvider?, bool>(
      (favorites) => favorites?.isFavorite(messageId) ?? false,
    );
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: still ? Duration.zero : const Duration(milliseconds: 220),
      reverseDuration: still
          ? Duration.zero
          : const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: .6, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: starred
          ? SizedBox(
              // The message keeps the star's state across version switches.
              key: ValueKey(messageId),
              width: 28,
              height: 28,
              child: Center(
                child: IosIconButton(
                  size: 16,
                  padding: const EdgeInsets.all(4),
                  tooltip: AppLocalizations.of(context)!.messageFavoriteRemove,
                  semanticLabel: AppLocalizations.of(
                    context,
                  )!.messageFavoriteRemove,
                  color: Theme.of(context).colorScheme.primary,
                  builder: (color) =>
                      FavoriteStarIcon(filled: true, size: 16, color: color),
                  onTap: onTap,
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
