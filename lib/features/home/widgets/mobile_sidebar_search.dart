import 'package:flutter/material.dart';

import '../../search/widgets/conversation_search_capsule.dart';

/// The sidebar's way into conversation search.
class MobileSidebarSearch extends StatelessWidget {
  const MobileSidebarSearch({
    super.key,
    required this.hint,
    required this.onTap,
    this.centered = false,
    this.actions = const [],
  });

  final String hint;
  final VoidCallback onTap;
  final bool centered;

  /// Other ways to find something, such as history and favorites.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: hint,
              onTap: onTap,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: ConversationSearchCapsule(
                  hint: hint,
                  alignment: centered
                      ? AlignmentDirectional.center
                      : AlignmentDirectional.centerStart,
                ).asHero(context),
              ),
            ),
          ),
          if (actions.isNotEmpty) const SizedBox(width: 4),
          ...actions,
        ],
      ),
    );
  }
}
