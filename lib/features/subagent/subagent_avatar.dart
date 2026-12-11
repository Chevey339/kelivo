import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../core/models/conversation.dart';
import '../../core/providers/assistant_provider.dart';
import '../../core/services/subagent/delegation.dart';
import '../../l10n/app_localizations.dart';
import '../home/widgets/assistant_avatar.dart';

class GeneralSubagentAvatar extends StatelessWidget {
  const GeneralSubagentAvatar({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary.withValues(alpha: .12),
      ),
      child: Icon(LucideIcons.bot, size: size * .62, color: cs.primary),
    );
  }
}

String subagentName(BuildContext context, Conversation child) =>
    child.subagent?['agent'] == Delegation.general
    ? AppLocalizations.of(context)!.subagentGeneral
    : child.subagent?['name'] as String? ?? '';
Widget subagentPreviewAvatar(BuildContext context, String? key) {
  if (key == null || key == Delegation.general) {
    return const GeneralSubagentAvatar(size: 22);
  }
  final assistant = context
      .read<AssistantProvider?>()
      ?.assistants
      .where((a) => a.name == key || a.id == key)
      .firstOrNull;
  return AssistantAvatar(assistant: assistant, fallbackName: key, size: 22);
}

Widget subagentAvatar(BuildContext context, Conversation child, double size) =>
    child.subagent?['agent'] == Delegation.general
    ? GeneralSubagentAvatar(size: size)
    : AssistantAvatar(
        assistant: context.read<AssistantProvider>().getById(
          child.assistantId ?? '',
        ),
        fallbackName: subagentName(context, child),
        size: size,
      );

class SubagentAvatarStack extends StatelessWidget {
  const SubagentAvatarStack({
    super.key,
    required this.children,
    required this.size,
  });
  final Iterable<Conversation> children;
  final double size;
  @override
  Widget build(BuildContext context) {
    final seen = <Object?>{};
    final avatars = children
        .where((c) => seen.add(c.subagent?['agent'] ?? c.assistantId))
        .take(3)
        .toList();
    if (avatars.isEmpty) return const SizedBox.shrink();
    final stride = size * .72;
    return SizedBox(
      height: size,
      width: size + stride * (avatars.length - 1),
      child: Stack(
        children: [
          for (final (i, c) in avatars.indexed)
            PositionedDirectional(
              start: stride * i,
              child: subagentAvatar(context, c, size),
            ),
        ],
      ),
    );
  }
}
