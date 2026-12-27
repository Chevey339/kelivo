import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/models/api_keys.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import 'key_group_forms.dart';

const keyStrategies = [
  LoadBalanceStrategy.roundRobin,
  LoadBalanceStrategy.random,
];

String keyStrategyLabel(AppLocalizations l, LoadBalanceStrategy strategy) =>
    switch (strategy) {
      LoadBalanceStrategy.roundRobin => l.multiKeyPageStrategyRoundRobin,
      LoadBalanceStrategy.random => l.multiKeyPageStrategyRandom,
      LoadBalanceStrategy.priority => l.multiKeyPageStrategyPriority,
      LoadBalanceStrategy.leastUsed => l.multiKeyPageStrategyLeastUsed,
    };

class ProviderKeyList extends StatelessWidget {
  const ProviderKeyList({
    super.key,
    required this.config,
    required this.desktop,
    required this.testingKeyId,
    required this.onToggle,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
    this.header,
  });

  final ProviderConfig config;
  final bool desktop;
  final String? testingKeyId;
  final void Function(ApiKeyConfig, bool) onToggle;
  final ValueChanged<ApiKeyConfig> onTest, onEdit, onDelete;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final keys = config.apiKeys ?? const <ApiKeyConfig>[];
    final grouped = config.showKeyGroupSettings;
    final byGroup = grouped ? keys.groupListsBy((key) => key.groupId) : null;
    final modelCounts = <String, int>{};
    if (grouped) {
      for (final model in config.models) {
        final id = config.modelGroupId(model);
        modelCounts[id] = (modelCounts[id] ?? 0) + 1;
      }
    }
    return CustomScrollView(
      shrinkWrap: desktop,
      slivers: [
        if (header != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: header,
            ),
          ),
        if (byGroup != null)
          for (final group in config.groupsById.values)
            _section(
              byGroup[group.id] ?? const [],
              group: group,
              modelCount: modelCounts[group.id] ?? 0,
            )
        else
          _section(keys),
      ],
    );
  }

  Widget _section(
    List<ApiKeyConfig> keys, {
    ApiKeyGroup? group,
    int modelCount = 0,
  }) {
    final offset = group == null ? 0 : 1;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      sliver: SliverSectionCard(
        padding: EdgeInsets.zero,
        sliver: SliverList.separated(
          itemCount: keys.isEmpty ? 1 : keys.length + offset,
          separatorBuilder: (_, _) => const IosRowDivider(indent: 14),
          itemBuilder: (context, index) {
            if (index == 0 && group != null) {
              return KeyGroupHeader(
                config: config,
                group: group,
                desktop: desktop,
                modelCount: modelCount,
                keyCount: keys.length,
              );
            }
            if (keys.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text(AppLocalizations.of(context)!.multiKeyPageNoKeys),
                ),
              );
            }
            return _keyRow(context, keys[index - offset]);
          },
        ),
      ),
    );
  }

  Widget _keyRow(BuildContext context, ApiKeyConfig key) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final (status, color) = switch (key.status) {
      ApiKeyStatus.active => (
        l.multiKeyPageStatusActive,
        context.appColors.success,
      ),
      ApiKeyStatus.disabled => (
        l.multiKeyPageStatusDisabled,
        cs.onSurfaceVariant,
      ),
      ApiKeyStatus.error => (l.multiKeyPageStatusError, cs.error),
      ApiKeyStatus.rateLimited => (
        l.multiKeyPageStatusRateLimited,
        cs.tertiary,
      ),
    };
    final alias = key.name?.trim() ?? '';
    final value = key.key.trim();
    final label = alias.isNotEmpty
        ? alias
        : value.length <= 8
        ? '••••'
        : '${value.substring(0, 4)}••••${value.substring(value.length - 4)}';
    final name = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 14, fontWeight: AppFontWeights.medium),
    );
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(status, style: TextStyle(color: color, fontSize: 11)),
    );
    final buttonSize = desktop ? 32.0 : 40.0;
    Widget action(
      IconData icon,
      String tooltip,
      ValueChanged<ApiKeyConfig> onTap,
    ) => IosIconButton(
      icon: icon,
      size: desktop ? 16 : 19,
      minSize: buttonSize,
      color: icon == LucideIcons.trash2 ? cs.error : cs.onSurfaceVariant,
      tooltip: tooltip,
      onTap: () => onTap(key),
    );
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        14,
        desktop ? 4 : 8,
        8,
        desktop ? 4 : 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: desktop
                ? Wrap(
                    spacing: 8,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [name, badge],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [name, badge],
                  ),
          ),
          const SizedBox(width: 6),
          IosSwitch(
            value: key.isEnabled,
            onChanged: (v) => onToggle(key, v),
            width: desktop ? 36 : 41,
            height: desktop ? 21 : 24,
            semanticLabel: label,
          ),
          const SizedBox(width: 4),
          if (testingKeyId == key.id)
            SizedBox.square(
              dimension: buttonSize,
              child: const Center(
                child: SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            action(LucideIcons.heartPulse, l.multiKeyPageDetect, onTest),
          action(LucideIcons.pencil, l.multiKeyPageEdit, onEdit),
          action(LucideIcons.trash2, l.multiKeyPageDelete, onDelete),
        ],
      ),
    );
  }
}
