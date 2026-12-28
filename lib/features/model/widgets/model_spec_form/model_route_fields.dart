import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/models/model_spec.dart';
import '../../../../core/services/model_spec/model_spec_resolver.dart';
import '../../../../core/services/model_spec/model_list_metadata_cache.dart';
import '../../../../core/utils/provider_url.dart';
import '../../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/widgets/action_sheet.dart';
import '../../../../theme/app_font_weights.dart';
import '../../../../theme/app_semantic_colors.dart';
import '../../../media/widgets/creation_controls.dart';
import '../../../provider/widgets/key_group_forms.dart';
import '../../../provider/widgets/model_protocol.dart';
import 'model_spec_form_controller.dart';
import 'spec_field_header.dart';

class ModelRouteFields extends StatelessWidget {
  const ModelRouteFields({
    super.key,
    required this.controller,
    required this.desktop,
  });
  final ModelSpecFormController controller;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final cfg = controller.providerConfig;
    final draft = controller.draft;
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final selected = draft.apiProtocol;
    final chat =
        controller.spec.type == ModelType.chat && cfg.supportsChatProtocols;
    if (!chat && !cfg.hasKeyGroups) return const SizedBox.shrink();
    final id = controller.apiModelIdController.text.trim();
    final upstream = id.isEmpty ? '{model}' : id;
    final options = chat
        ? protocolOptions(l, cfg, upstream, groupId: draft.keyGroupId)
        : const <DesktopSelectOption<ChatProtocol?>>[];
    final url = chat
        ? resolveRequestUrl(controller.config, modelId: upstream, stream: false)
        : '';
    final scheme = url.indexOf('://');
    final pathStart = scheme < 0 ? 0 : url.indexOf('/', scheme + 3);
    final split = pathStart < 0 ? 0 : pathStart;
    final hint = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chat) ...[
          SpecFieldHeader(
            label: l.modelApiProtocol,
            source: selected == null
                ? SpecSource.fallback
                : SpecSource.override,
            overridden: selected != null,
            onReset: () => controller.setProtocol(null),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 7,
              children: [
                Text(l.modelProtocolHint, style: hint),
                if (ModelListMetadataCache.instance
                        .lookup(cfg, upstream)
                        ?.endpoints
                        .forGroup(draft.keyGroupId)
                    case final endpoints? when endpoints != ChatEndpoints.none)
                  Text(l.modelProtocolSupportHint, style: hint),
                if (desktop)
                  DesktopSelectDropdown<ChatProtocol?>(
                    value: selected,
                    options: options,
                    semanticLabel: l.modelApiProtocol,
                    triggerFillColor: context.appColors.surfaceFill,
                    wrapTriggerLabel: true,
                    onSelected: controller.setProtocol,
                  )
                else
                  CreationAction(
                    icon: const Icon(LucideIcons.chevronDown, size: 14),
                    onPressed: () => showMobileActionSheet(
                      context,
                      title: l.modelApiProtocol,
                      items: [
                        for (final opt in options)
                          ActionSheetItem(
                            icon: LucideIcons.plug,
                            label: opt.label,
                            subtitle: opt.subtitle,
                            checked: opt.value == selected,
                            onTap: () => controller.setProtocol(opt.value),
                          ),
                      ],
                    ),
                    child: Text(
                      options.firstWhere((o) => o.value == selected).label,
                    ),
                  ),
                Text.rich(
                  TextSpan(
                    text: '${l.modelProtocolUrl}  ',
                    style: hint,
                    children: [
                      TextSpan(
                        text: url.substring(0, split),
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      TextSpan(
                        text: url.substring(split),
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: AppFontWeights.semibold,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        if (cfg.hasKeyGroups) ...[
          SpecFieldHeader(
            label: l.keyGroupTitle,
            source: draft.keyGroupId.isEmpty
                ? SpecSource.fallback
                : SpecSource.override,
            overridden: draft.keyGroupId.isNotEmpty,
            onReset: () => controller.setKeyGroup(''),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: KeyGroupPicker(
              config: cfg,
              desktop: desktop,
              value: draft.keyGroupId,
              onChanged: (id) => controller.setKeyGroup(id!),
            ),
          ),
        ],
      ],
    );
  }
}
