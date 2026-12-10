import 'package:Kelivo/features/chat/utils/prompt_injection_selection.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../core/models/instruction_injection.dart';
import '../../../core/providers/instruction_injection_provider.dart';
import '../../../core/providers/instruction_injection_group_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../core/services/haptics.dart';
import '../../../features/instruction_injection/pages/instruction_injection_page.dart';
import '../../../theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import '../../../shared/widgets/section_card.dart';

/// Bottom sheet for displaying instruction injection items on mobile/tablet.
///
/// This widget shows a list of instruction injection prompts that can be
/// toggled on/off for the current assistant.
class InstructionInjectionSheet extends StatelessWidget {
  const InstructionInjectionSheet({
    super.key,
    required this.assistantId,
    this.conversationId,
  });

  final String? assistantId;
  final String? conversationId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        minChildSize: 0.45,
        builder: (ctx, controller) {
          final cs = Theme.of(ctx).colorScheme;
          final provider = ctx.watch<InstructionInjectionProvider>();
          final groupUi = ctx.watch<InstructionInjectionGroupProvider>();

          final items = provider.items;
          final activeIds = promptSelectionIds(
            ctx,
            kind: PromptSelectionKind.instruction,
            assistantId: assistantId,
            conversationId: conversationId,
          ).toSet();

          final Map<String, List<InstructionInjection>> grouped =
              <String, List<InstructionInjection>>{};
          for (final item in items) {
            final g = item.group.trim();
            (grouped[g] ??= <InstructionInjection>[]).add(item);
          }
          final groupNames = grouped.keys.toList()
            ..sort((a, b) {
              final aa = a.trim();
              final bb = b.trim();
              if (aa.isEmpty && bb.isNotEmpty) return -1;
              if (aa.isNotEmpty && bb.isEmpty) return 1;
              return aa.toLowerCase().compareTo(bb.toLowerCase());
            });

          return Column(
            children: [
              _SheetTopBar(
                title: l10n.instructionInjectionTitle,
                onBack: () => Navigator.of(ctx).maybePop(),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    if (conversationId != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          l10n.conversationPromptScope,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 32, bottom: 24),
                        child: Center(
                          child: Text(
                            l10n.instructionInjectionEmptyMessage,
                            style: TextStyle(
                              color: cs.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      )
                    else
                      for (final groupName in groupNames) ...[
                        _GroupHeader(
                          title: groupName.trim().isEmpty
                              ? l10n.instructionInjectionUngroupedGroup
                              : groupName.trim(),
                          collapsed: groupUi.isCollapsed(groupName),
                          onToggle: () => ctx
                              .read<InstructionInjectionGroupProvider>()
                              .toggleCollapsed(groupName),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.topCenter,
                          child: groupUi.isCollapsed(groupName)
                              ? const SizedBox.shrink()
                              : Column(
                                  children: [
                                    for (
                                      int i = 0;
                                      i < (grouped[groupName]?.length ?? 0);
                                      i++
                                    )
                                      Padding(
                                        padding: EdgeInsets.only(
                                          bottom:
                                              i ==
                                                  (grouped[groupName]!.length -
                                                      1)
                                              ? 12
                                              : 8,
                                        ),
                                        child: _InstructionInjectionRow(
                                          label:
                                              (grouped[groupName]![i].title)
                                                  .trim()
                                                  .isEmpty
                                              ? l10n.instructionInjectionDefaultTitle
                                              : grouped[groupName]![i].title,
                                          selected: activeIds.contains(
                                            grouped[groupName]![i].id,
                                          ),
                                          onTap: () async {
                                            Haptics.light();
                                            await togglePromptSelection(
                                              ctx,
                                              grouped[groupName]![i].id,
                                              kind: PromptSelectionKind
                                                  .instruction,
                                              assistantId: assistantId,
                                              conversationId: conversationId,
                                            );
                                          },
                                          onLongPress: () async {
                                            Haptics.medium();
                                            final item = grouped[groupName]![i];
                                            final result =
                                                await showModalBottomSheet<
                                                  Map<String, String>?
                                                >(
                                                  context: ctx,
                                                  isScrollControlled: true,
                                                  backgroundColor:
                                                      ctx.overlaySurface,
                                                  shape: const RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.vertical(
                                                          top: Radius.circular(
                                                            16,
                                                          ),
                                                        ),
                                                  ),
                                                  builder: (_) =>
                                                      InstructionInjectionEditSheet(
                                                        item: item,
                                                      ),
                                                );
                                            if (result != null) {
                                              if (!ctx.mounted) return;
                                              final title =
                                                  result['title']?.trim() ?? '';
                                              final prompt =
                                                  result['prompt']?.trim() ??
                                                  '';
                                              final group =
                                                  result['group']?.trim() ?? '';
                                              if (title.isEmpty ||
                                                  prompt.isEmpty) {
                                                return;
                                              }
                                              await ctx
                                                  .read<
                                                    InstructionInjectionProvider
                                                  >()
                                                  .update(
                                                    item.copyWith(
                                                      title: title,
                                                      prompt: prompt,
                                                      group: group,
                                                    ),
                                                  );
                                            }
                                          },
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SheetTopBar extends StatelessWidget {
  const _SheetTopBar({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 52,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            _NavIconButton(icon: Lucide.backArrow(context), onTap: onBack),
            Expanded(
              child: Center(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: AppFontWeights.emphasis,
                    color: cs.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 40),
          ],
        ),
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  const _NavIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: 40,
      height: 40,
      child: IosCardPress(
        borderRadius: BorderRadius.circular(12),
        baseColor: Colors.transparent,
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.zero,
        onTap: () {
          Haptics.light();
          onTap();
        },
        child: Center(child: Icon(icon, size: 20, color: cs.onSurface)),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.collapsed,
    required this.onToggle,
  });

  final String title;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final textBase = cs.onSurface;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Center(
                child: AnimatedRotation(
                  turns:
                      (collapsed ? 0.0 : 0.25) *
                      Lucide.expandTurnSign(context), // right -> down
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    Lucide.forwardChevron(context),
                    size: 16,
                    color: textBase.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: AppFontWeights.emphasis,
                  color: textBase,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstructionInjectionRow extends StatelessWidget {
  const _InstructionInjectionRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final onColor = selected ? cs.primary : cs.onSurface;
    final radius = BorderRadius.circular(14);
    return SizedBox(
      height: 48,
      child: IosCardPress(
        borderRadius: radius,
        baseColor: sheetTileColor(context),
        duration: const Duration(milliseconds: 260),
        onTap: onTap,
        onLongPress: onLongPress,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Icon(Lucide.Layers, size: 20, color: onColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: AppFontWeights.medium,
                  color: onColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (selected)
              Icon(Lucide.Check, size: 18, color: cs.primary)
            else
              const SizedBox(width: 18),
          ],
        ),
      ),
    );
  }
}

/// Shows the instruction injection bottom sheet.
///
/// This is a convenience function to show the sheet with proper styling.
Future<void> showInstructionInjectionSheet(
  BuildContext context, {
  required String? assistantId,
  String? conversationId,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.overlaySurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      return InstructionInjectionSheet(
        assistantId: assistantId,
        conversationId: conversationId,
      );
    },
  );
}
