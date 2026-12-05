import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../widgets/message_favorites_list.dart';

/// The mobile favorites list. Completes with the reply that was chosen.
class MessageFavoritesPage extends StatelessWidget {
  const MessageFavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Lucide.ArrowLeft),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(AppLocalizations.of(context)!.messageFavoritesTitle),
      ),
      body: MessageFavoritesList(
        onOpen: (favorite) => Navigator.of(context).pop(favorite),
      ),
    );
  }
}
