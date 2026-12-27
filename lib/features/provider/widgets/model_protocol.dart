import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/model_spec.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/model_list_metadata_cache.dart';
import '../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../core/utils/provider_url.dart';
import '../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';

String modelRouteLabel(ProviderConfig cfg, String id) {
  final name = ModelSpecResolver.instance.spec(cfg, id).displayName;
  final group = cfg.modelGroupName(id);
  return group == null ? name : '$name | $group';
}

List<DesktopSelectOption<ChatProtocol?>> protocolOptions(
  AppLocalizations l,
  ProviderConfig cfg,
  String upstream, {
  bool batch = false,
  String groupId = '',
}) {
  final endpoints = ModelListMetadataCache.instance
      .lookup(cfg, upstream)
      ?.endpoints
      .forGroup(groupId);
  String detail(ChatProtocol? protocol) {
    final url = resolveRequestUrl(
      cfg.forProtocol(protocol),
      modelId: upstream,
      stream: false,
    );
    final path = Uri.tryParse(url)?.path ?? url;
    return !batch && protocol != null && endpoints?.supports(protocol) == true
        ? '$path · ${l.modelProtocolSupported}'
        : path;
  }

  return [
    DesktopSelectOption(
      value: null,
      label: l.modelProtocolAuto,
      subtitle: detail(null),
    ),
    for (final p in ChatProtocol.values)
      DesktopSelectOption(value: p, label: p.label, subtitle: detail(p)),
  ];
}

ChatProtocol? suggestedProtocol(
  ProviderConfig cfg,
  String upstream, {
  String groupId = '',
}) => ModelListMetadataCache.instance
    .lookup(cfg, upstream)
    ?.endpoints
    .forGroup(groupId)
    .suggested(upstream, cfg.defaultProtocol);

/// Only restore the protocol we actually changed. Other edits made while the
/// undo button is visible (including newly added models) must survive.
typedef ProtocolChanges =
    Map<String, ({ChatProtocol? before, ChatProtocol? after})>;

ProviderConfig withProtocols(
  ProviderConfig cfg,
  ProtocolChanges changes, {
  bool undo = false,
}) {
  if (changes.isEmpty) return cfg;
  final overrides = Map.of(cfg.modelOverrides);
  final active = cfg.models.toSet();
  for (final change in changes.entries) {
    final id = change.key;
    final value = change.value;
    if (!active.contains(id) ||
        cfg.modelProtocol(id) != (undo ? value.after : value.before)) {
      continue;
    }
    final protocol = undo ? value.before : value.after;
    final data = <String, dynamic>{...?overrides[id] as Map?}
      ..remove('apiProtocol');
    if (protocol != null) data['apiProtocol'] = protocol.name;
    if (data.isEmpty) {
      overrides.remove(id);
    } else {
      overrides[id] = data;
    }
  }
  return cfg.copyWith(modelOverrides: overrides);
}

void showProtocolUndo(
  BuildContext context,
  String providerId,
  ProtocolChanges changes, {
  required bool declared,
}) {
  if (changes.isEmpty) return;
  final l = AppLocalizations.of(context)!;
  final settings = context.read<SettingsProvider>();
  showAppSnackBar(
    context,
    message: declared
        ? l.modelProtocolApplied(changes.length)
        : l.modelProtocolUpdated(changes.length),
    type: NotificationType.success,
    actionLabel: l.providerDetailPageUndoButton,
    onAction: () async {
      final cfg = settings.providerConfigs[providerId];
      if (cfg != null) {
        await settings.setProviderConfig(
          providerId,
          withProtocols(cfg, changes, undo: true),
        );
      }
    },
  );
}

Future<void> showBatchProtocols(
  BuildContext context,
  ProviderConfig cfg,
  Set<String> selected, {
  required VoidCallback onApplied,
}) async {
  final ids = selected
      .where(
        (id) => ModelSpecResolver.instance.spec(cfg, id).type == ModelType.chat,
      )
      .toList();
  if (ids.isEmpty) return;
  final l = AppLocalizations.of(context)!;
  final settings = context.read<SettingsProvider>();
  Future<void> apply(ChatProtocol? value, {bool declared = false}) async {
    if (!settings.providerConfigs.containsKey(cfg.id) &&
        !SettingsProvider.isBuiltInProvider(cfg.id)) {
      return;
    }
    final current = settings.getProviderConfig(cfg.id);
    if (!current.supportsChatProtocols) return;
    final changes = <String, ({ChatProtocol? before, ChatProtocol? after})>{};
    for (final id in ids) {
      final before = current.modelProtocol(id);
      final after = declared
          ? suggestedProtocol(
              current,
              current.upstreamId(id),
              groupId: current.modelGroupId(id),
            )
          : value;
      if (before == after || declared && after == null) continue;
      changes[id] = (before: before, after: after);
    }
    if (changes.isNotEmpty) {
      await settings.setProviderConfig(cfg.id, withProtocols(current, changes));
    }
    if (!context.mounted) return;
    showProtocolUndo(context, cfg.id, changes, declared: declared);
    onApplied();
  }

  final box = context.findRenderObject() as RenderBox;
  await showAdaptiveActionMenu(
    context,
    anchor: box.localToGlobal(Offset(0, box.size.height)),
    title: l.modelApiProtocol,
    items: [
      if (ids.any(
        (id) =>
            suggestedProtocol(
              cfg,
              cfg.upstreamId(id),
              groupId: cfg.modelGroupId(id),
            ) !=
            null,
      ))
        ActionSheetItem(
          icon: LucideIcons.wandSparkles,
          label: l.modelProtocolFromRelay,
          onTap: () => apply(null, declared: true),
        ),
      for (final opt in protocolOptions(l, cfg, '{model}', batch: true))
        ActionSheetItem(
          icon: LucideIcons.plug,
          label: opt.label,
          subtitle: opt.subtitle,
          onTap: () => apply(opt.value),
        ),
    ],
  );
}

class ProtocolHint extends StatelessWidget {
  const ProtocolHint(this.config, {super.key});
  final ProviderConfig config;

  @override
  Widget build(BuildContext context) {
    if (!config.supportsChatProtocols) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final n = config.differentProtocolCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Text(
        n == 0 ? l.modelProtocolDefaultHint : l.modelProtocolDifferent(n),
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

Widget? modelRouteTags(ProviderConfig cfg, String id) {
  final group = cfg.modelGroupName(id);
  final protocol = cfg.supportsChatProtocols ? cfg.modelProtocol(id) : null;
  final showProtocol = protocol != null && protocol != cfg.defaultProtocol;
  if (!showProtocol && group == null) return null;
  return Wrap(
    spacing: 4,
    runSpacing: 3,
    children: [
      if (showProtocol) _RouteTag(protocol.tag, LucideIcons.plug),
      if (group != null) _RouteTag(group, LucideIcons.keyRound),
    ],
  );
}

class _RouteTag extends StatelessWidget {
  const _RouteTag(this.label, this.icon);
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      constraints: const BoxConstraints(maxWidth: 130),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: .26)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 3,
        children: [
          Icon(icon, size: 11, color: color),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                height: 1.3,
                fontWeight: AppFontWeights.medium,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> resetModelProtocol(
  SettingsProvider settings,
  String providerId,
  String modelId,
  ChatProtocol protocol,
) async {
  final cfg = settings.providerConfigs[providerId];
  if (cfg == null ||
      !cfg.supportsChatProtocols ||
      cfg.modelProtocol(modelId) != protocol) {
    return;
  }
  await settings.setProviderConfig(
    providerId,
    withProtocols(cfg, {modelId: (before: protocol, after: null)}),
  );
}

class ProtocolFailureHint extends StatelessWidget {
  const ProtocolFailureHint(
    this.config,
    this.id, {
    super.key,
    required this.onReset,
  });
  final ProviderConfig config;
  final String id;
  final VoidCallback onReset;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final protocol = config.modelProtocol(id);
    if (!config.supportsChatProtocols || protocol == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l.modelProtocolFailure(protocol.tag),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Flexible(
            flex: 1,
            child: TextButton(
              onPressed: () async {
                final settings = context.read<SettingsProvider>();
                await resetModelProtocol(settings, config.id, id, protocol);
                if (context.mounted) onReset();
              },
              child: Text(l.modelProtocolReset),
            ),
          ),
        ],
      ),
    );
  }
}
