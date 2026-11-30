import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../theme/app_semantic_colors.dart';

/// Shared by the sidebar entry and the search page, so the capsule the user
/// tapped carries into the page instead of being replaced by it.
const conversationSearchHeroTag = 'conversation-search-field';

/// Where the search page's text starts inside the capsule.
const conversationSearchTextInset = 38.0;

/// The search capsule with its icon and placeholder.
///
/// [progress] 0 is the sidebar entry, content centred; 1 is the search field,
/// content at the start where the typed text goes.
class ConversationSearchCapsule extends StatelessWidget {
  const ConversationSearchCapsule({
    super.key,
    required this.hint,
    this.progress = 0,
    this.showHint = true,
  });

  final String hint;
  final double progress;
  final bool showHint;

  static Hero hero(
    BuildContext context, {
    required Widget child,
    required String hint,
  }) => Hero(
    tag: conversationSearchHeroTag,
    transitionOnUserGestures:
        Theme.of(context).platform == TargetPlatform.iOS &&
        !MediaQuery.disableAnimationsOf(context),
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    flightShuttleBuilder: (_, animation, _, _, _) => AnimatedBuilder(
      animation: animation,
      builder: (context, _) => ConversationSearchCapsule(
        hint: hint,
        progress: Curves.easeOutCubic.transform(animation.value),
      ),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = cs.onSurface.withValues(alpha: .55);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: context.appColors.surfaceFill.withValues(alpha: .8),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Align(
          alignment: AlignmentDirectional.lerp(
            AlignmentDirectional.center,
            AlignmentDirectional.centerStart,
            progress,
          )!,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Lucide.Search, size: 16, color: color),
              const SizedBox(width: 8),
              if (showHint)
                Flexible(
                  child: Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontSize: 14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
