import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../shared/widgets/plain_text_input.dart';
import '../../../theme/app_semantic_colors.dart';

/// Shared by the sidebar entry and the search page, so the capsule the user
/// tapped carries into the page instead of being replaced by it.
const conversationSearchHeroTag = 'conversation-search-field';

const _horizontalInset = 14.0;
const _iconSize = 16.0;
const _iconGap = 8.0;
const conversationSearchTextPadding = EdgeInsetsDirectional.only(
  start: _horizontalInset + _iconSize + _iconGap,
  end: _horizontalInset,
);

/// The search capsule with its icon and placeholder.
class ConversationSearchCapsule extends StatelessWidget {
  const ConversationSearchCapsule({
    super.key,
    required this.hint,
    this.alignment = AlignmentDirectional.centerStart,
    this.showHint = true,
  });

  final String hint;
  final AlignmentDirectional alignment;
  final bool showHint;

  static TextStyle hintStyleOf(BuildContext context) =>
      PlainTextInput.resolveTextStyle(context).copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .55),
      );

  Hero asHero(BuildContext context) => Hero(
    tag: conversationSearchHeroTag,
    transitionOnUserGestures:
        Theme.of(context).platform == TargetPlatform.iOS &&
        !MediaQuery.disableAnimationsOf(context),
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    // The sidebar supplies the placeholder for both directions of the flight.
    flightShuttleBuilder: showHint
        ? (_, animation, _, _, _) {
            if (alignment == AlignmentDirectional.centerStart) return this;
            return AnimatedBuilder(
              animation: animation,
              builder: (context, _) => ConversationSearchCapsule(
                hint: hint,
                alignment: AlignmentDirectional.lerp(
                  alignment,
                  AlignmentDirectional.centerStart,
                  Curves.easeOutCubic.transform(animation.value),
                )!,
              ),
            );
          }
        : null,
    child: this,
  );

  @override
  Widget build(BuildContext context) {
    final hintStyle = hintStyleOf(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: _horizontalInset),
        decoration: BoxDecoration(
          color: context.appColors.surfaceFill.withValues(alpha: .8),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Align(
          alignment: alignment,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Lucide.Search, size: _iconSize, color: hintStyle.color),
              const SizedBox(width: _iconGap),
              if (showHint)
                Flexible(
                  child: Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: hintStyle,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
