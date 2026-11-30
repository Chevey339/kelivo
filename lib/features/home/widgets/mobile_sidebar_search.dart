import 'package:flutter/material.dart';

import '../../search/widgets/conversation_search_capsule.dart';

/// The sidebar's way into conversation search.
class MobileSidebarSearch extends StatelessWidget {
  const MobileSidebarSearch({
    super.key,
    required this.hint,
    required this.onTap,
    this.historyButton,
  });

  final String hint;
  final VoidCallback onTap;
  final Widget? historyButton;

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
                child: ConversationSearchCapsule.hero(
                  context,
                  hint: hint,
                  child: ConversationSearchCapsule(hint: hint),
                ),
              ),
            ),
          ),
          if (historyButton != null) ...[
            const SizedBox(width: 4),
            historyButton!,
          ],
        ],
      ),
    );
  }
}
