import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../widgets/message_favorites_list.dart';

/// The mobile favorites list. Completes with the reply that was chosen.
class MessageFavoritesPage extends StatelessWidget {
  const MessageFavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IosIconButton(
          icon: Lucide.backArrow(context),
          size: 22,
          color: Theme.of(context).colorScheme.onSurface,
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        title: Text(AppLocalizations.of(context)!.messageFavoritesTitle),
      ),
      body: MessageFavoritesList(
        onOpen: (favorite) => Navigator.of(context).pop(favorite),
      ),
    );
  }
}
