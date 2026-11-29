import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/update_provider.dart';
import '../../../l10n/app_localizations.dart';

class UpdateRestartOverlay extends StatelessWidget {
  const UpdateRestartOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final version = context.select(
      (UpdateProvider u) => u.restarting ? u.release?.version : null,
    );
    final l = AppLocalizations.of(context)!;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (version != null)
          Positioned.fill(
            child: BlockSemantics(
              child: Material(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/app_icon.png',
                          width: 64,
                          height: 64,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l.appUpdateInstalling(version),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l.appUpdateReopen,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (!MediaQuery.disableAnimationsOf(context)) ...[
                        const SizedBox(height: 20),
                        const SizedBox(
                          width: 200,
                          child: LinearProgressIndicator(minHeight: 4),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
