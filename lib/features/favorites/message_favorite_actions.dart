import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/database/message_favorites_repository.dart';
import '../../core/providers/message_favorites_provider.dart';
import '../../desktop/hotkeys/chat_action_bus.dart';
import '../../desktop/message_favorites_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/snackbar.dart';
import 'pages/message_favorites_page.dart';

/// Stars a reply, or removes its star. Both are confirmed where the user is
/// working, and a removal can be taken back.
Future<void> toggleMessageFavorite(
  BuildContext context,
  String messageId,
) async {
  final favorites = context.read<MessageFavoritesProvider>();
  if (favorites.isFavorite(messageId)) {
    return removeMessageFavorite(context, messageId);
  }
  await favorites.add(messageId);
  if (!context.mounted) return;
  showAppSnackBar(
    context,
    message: AppLocalizations.of(context)!.messageFavoriteAdded,
    type: NotificationType.success,
    actionLabel: AppLocalizations.of(context)!.messageFavoriteView,
    onAction: () {
      if (context.mounted) openMessageFavorites(context);
    },
  );
}

Future<void> removeMessageFavorite(
  BuildContext context,
  String messageId,
) async {
  final favorites = context.read<MessageFavoritesProvider>();
  final starredAt = await favorites.remove(messageId);
  if (starredAt == null || !context.mounted) return;
  showAppSnackBar(
    context,
    message: AppLocalizations.of(context)!.messageFavoriteRemoved,
    type: NotificationType.success,
    // Long enough to read the list again and change one's mind.
    duration: const Duration(seconds: 5),
    actionLabel: AppLocalizations.of(context)!.messageFavoriteUndo,
    // Undone into the place it had, not to the top of the list.
    onAction: () => favorites.add(messageId, at: starredAt),
  );
}

/// Opens the favorites list: a centred panel on desktop, a page elsewhere.
/// Choosing a reply returns to it in its conversation.
Future<void> openMessageFavorites(BuildContext context) async {
  final desktop =
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;
  final favorite = desktop
      ? await showMessageFavoritesDialog(context)
      : await Navigator.of(context).push<MessageFavorite>(
          MaterialPageRoute(builder: (_) => const MessageFavoritesPage()),
        );
  if (favorite == null) return;
  // The version that was starred may not be the one the conversation shows.
  ChatActionBus.instance.fireNavigation(
    OpenConversationMessage(
      favorite.conversationId,
      favorite.messageId,
      selectVersion: true,
    ),
  );
}

/// [body] of a delete confirmation, followed by what happens to the
/// [favorites] among the things about to be deleted.
String withFavoritesDeleteNotice(
  AppLocalizations l10n,
  String body,
  int favorites,
) => favorites == 0
    ? body
    : '$body\n\n${l10n.messageFavoritesDeleteNotice(favorites)}';

/// How many starred replies [conversationIds] hold between them.
Future<int> favoritesInConversations(
  BuildContext context,
  Iterable<String> conversationIds,
) async =>
    await context.read<MessageFavoritesProvider?>()?.countInConversations(
      conversationIds,
    ) ??
    0;
