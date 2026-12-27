import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/api_keys.dart';
import '../../../core/services/provider_key_testing.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/model_spec/provider_model_catalog.dart';
import '../../../desktop/widgets/desktop_select_dropdown.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../theme/app_font_weights.dart';
import '../../../theme/app_semantic_colors.dart';
import '../../media/widgets/creation_controls.dart';

String keyGroupLabel(AppLocalizations l, ApiKeyGroup group) =>
    group.name.isEmpty ? l.keyGroupDefault : group.name;

class KeyGroupPicker extends StatelessWidget {
  const KeyGroupPicker({
    super.key,
    required this.config,
    required this.desktop,
    required this.value,
    required this.onChanged,
    this.allowNew = false,
  });
  final ProviderConfig config;
  final bool desktop, allowNew;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final options = [
      for (final group in config.groupsById.values)
        DesktopSelectOption<String?>(
          value: group.id,
          label: keyGroupLabel(l, group),
          subtitle: group.enabled
              ? l.keyGroupSummary(
                  config.models
                      .where((m) => config.modelGroupId(m) == group.id)
                      .length,
                  config.apiKeys?.where((k) => k.groupId == group.id).length ??
                      0,
                )
              : l.multiKeyPageStatusDisabled,
        ),
      if (allowNew)
        DesktopSelectOption<String?>(
          value: null,
          label: l.keyGroupNew,
          icon: LucideIcons.plus,
        ),
    ];
    if (desktop) {
      return DesktopSelectDropdown<String?>(
        value: value,
        options: options,
        onSelected: onChanged,
        semanticLabel: l.keyGroupTitle,
        triggerFillColor: context.appColors.surfaceFill,
        wrapTriggerLabel: true,
      );
    }
    return CreationAction(
      icon: const Icon(LucideIcons.chevronDown, size: 14),
      onPressed: () => showMobileActionSheet(
        context,
        title: l.keyGroupTitle,
        items: [
          for (final opt in options)
            ActionSheetItem(
              icon: opt.icon ?? LucideIcons.keyRound,
              label: opt.label,
              subtitle: opt.subtitle,
              checked: opt.value == value,
              onTap: () => onChanged(opt.value),
            ),
        ],
      ),
      child: Text(
        options.where((o) => o.value == value).firstOrNull?.label ??
            l.keyGroupDefault,
      ),
    );
  }
}

Future<List<ApiKeyConfig>?> editProviderKeys(
  BuildContext context,
  String providerId, {
  required bool desktop,
  ApiKeyConfig? key,
}) async {
  final settings = context.read<SettingsProvider>();
  final l = AppLocalizations.of(context)!;
  final cfg = settings.getProviderConfig(providerId);
  final edit = await showAdaptiveForm<_KeyEdit>(
    context,
    desktop: desktop,
    builder: (_) => _KeyForm(config: cfg, desktop: desktop, initial: key),
  );
  if (edit == null) return null;
  if (!settings.providerConfigs.containsKey(providerId) &&
      !SettingsProvider.isBuiltInProvider(providerId)) {
    return null;
  }
  final current = settings.getProviderConfig(providerId);
  if (current.isOAuth || current.baseUrl != cfg.baseUrl) {
    return null;
  }
  final keys = [...?current.apiKeys];
  final known = {
    for (final k in keys)
      if (k.id != key?.id) k.key.trim(),
  };
  final values = edit.values.where(known.add).toList();
  if (values.isEmpty) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        message: l.multiKeyPageDuplicateKeyWarning,
        type: NotificationType.warning,
      );
    }
    return null;
  }
  if (edit.create && !_validName(l, current, edit.group)) return null;
  final group = edit.create
      ? ApiKeyGroup.create(edit.group)
      : current.groupsById[edit.group];
  if (group == null) return null;
  final added = <ApiKeyConfig>[];
  if (key == null) {
    for (final value in values) {
      added.add(ApiKeyConfig.create(value, groupId: group.id));
    }
    keys.addAll(added);
  } else {
    final index = keys.indexWhere((k) => k.id == key.id);
    if (index < 0) return null;
    final changed = values.single != key.key || key.groupId != group.id;
    keys[index] = keys[index].copyWith(
      name: edit.name,
      priority: edit.priority,
      key: values.single,
      groupId: group.id,
      status: changed ? ApiKeyStatus.active : null,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }
  await settings.setProviderConfig(
    providerId,
    current.copyWith(
      apiKeys: keys,
      multiKeyEnabled: true,
      keyGroups: edit.create ? [...current.keyGroups, group] : null,
    ),
  );
  if (key == null && context.mounted) {
    showAppSnackBar(
      context,
      message: l.multiKeyPageImportedSnackbar(added.length),
      type: NotificationType.success,
    );
  }
  return added;
}

typedef _KeyEdit = ({
  List<String> values,
  String name,
  int priority,
  bool create,
  String group,
});

class _KeyForm extends StatefulWidget {
  const _KeyForm({required this.config, required this.desktop, this.initial});
  final ProviderConfig config;
  final bool desktop;
  final ApiKeyConfig? initial;
  @override
  State<_KeyForm> createState() => _KeyFormState();
}

class _KeyFormState extends State<_KeyForm> {
  late final _keys = TextEditingController(text: widget.initial?.key);
  late final _alias = TextEditingController(text: widget.initial?.name);
  late final _priority = TextEditingController(
    text: widget.initial?.priority.toString(),
  );
  final _name = TextEditingController();
  late String? _group = widget.initial?.groupId ?? '';

  @override
  void dispose() {
    _keys.dispose();
    _alias.dispose();
    _priority.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final adding = widget.initial == null;
    final canSave =
        _keys.text.trim().isNotEmpty &&
        (_group != null || _validName(l, widget.config, _name.text));
    return AdaptiveForm(
      desktop: widget.desktop,
      title: adding ? l.multiKeyPageAdd : l.multiKeyPageEdit,
      actions: FormSheetActions(
        cancelLabel: l.multiKeyPageCancel,
        confirmLabel: adding ? l.multiKeyPageAdd : l.multiKeyPageSave,
        onCancel: () => Navigator.pop(context),
        onConfirm: !canSave
            ? null
            : () {
                final values = adding
                    ? _keys.text
                          .split(RegExp(r'[\s,，]+'))
                          .where((s) => s.isNotEmpty)
                          .toList()
                    : [_keys.text.trim()];
                Navigator.pop<_KeyEdit>(context, (
                  values: values,
                  name: _alias.text.trim(),
                  priority: (int.tryParse(_priority.text) ?? 5).clamp(1, 10),
                  create: _group == null,
                  group: _group ?? _name.text.trim(),
                ));
              },
      ),
      children: [
        if (!adding) _field(l.multiKeyPageAlias, _alias),
        IosFormTextField(
          label: l.multiKeyPageKey,
          controller: _keys,
          hintText: adding ? l.multiKeyPageAddHint : null,
          inlineLabel: false,
          outerPadding: EdgeInsets.zero,
          textAlign: TextAlign.start,
          maxLines: adding ? 4 : 1,
          minLines: adding ? 3 : 1,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        Text(
          l.keyGroupTitle,
          style: TextStyle(fontSize: 13, fontWeight: AppFontWeights.medium),
        ),
        const SizedBox(height: 6),
        KeyGroupPicker(
          config: widget.config,
          desktop: widget.desktop,
          value: _group,
          allowNew: true,
          onChanged: (id) => setState(() => _group = id),
        ),
        if (_group == null)
          _field(l.keyGroupName, _name, onChanged: (_) => setState(() {})),
        _hint(context, l.keyGroupHint),
        if (!adding)
          _field(
            l.multiKeyPagePriority,
            _priority,
            keyboard: TextInputType.number,
          ),
      ],
    );
  }
}

bool _validName(
  AppLocalizations l,
  ProviderConfig cfg,
  String name, {
  String? except,
}) =>
    name.trim().isNotEmpty &&
    !cfg.groupsById.values.any(
      (g) =>
          g.id != except &&
          keyGroupLabel(l, g).toLowerCase() == name.trim().toLowerCase(),
    );

Widget _field(
  String label,
  TextEditingController controller, {
  ValueChanged<String>? onChanged,
  TextInputType? keyboard,
  String? hint,
}) => IosFormTextField(
  label: label,
  controller: controller,
  inlineLabel: false,
  textAlign: TextAlign.start,
  hintText: hint,
  outerPadding: const EdgeInsets.symmetric(vertical: 8),
  onChanged: onChanged,
  keyboardType: keyboard,
);

Widget _hint(BuildContext context, String label) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Text(
    label,
    style: TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  ),
);

class KeyGroupHeader extends StatelessWidget {
  const KeyGroupHeader({
    super.key,
    required this.config,
    required this.group,
    required this.desktop,
    this.onChanged,
  });
  final ProviderConfig config;
  final ApiKeyGroup group;
  final bool desktop;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final count = config.models
        .where((m) => config.modelGroupId(m) == group.id)
        .length;
    final keys =
        config.apiKeys?.where((k) => k.groupId == group.id).length ?? 0;
    return IosCardPress(
      onTap: () async {
        final settings = context.read<SettingsProvider>();
        final changed = await showAdaptiveForm<bool>(
          context,
          desktop: desktop,
          builder: (_) => _GroupForm(
            config: config,
            group: group,
            desktop: desktop,
            settings: settings,
          ),
        );
        if (changed == true && context.mounted) onChanged?.call();
      },
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  keyGroupLabel(l, group),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: AppFontWeights.semibold,
                  ),
                ),
                Text(
                  [
                    l.keyGroupSummary(count, keys),
                    '× ${group.priceRate ?? config.priceRate}',
                    if (!group.enabled) l.multiKeyPageStatusDisabled,
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: l.keyGroupSettings,
            child: const Icon(LucideIcons.settings2, size: 16),
          ),
        ],
      ),
    );
  }
}

class _GroupForm extends StatefulWidget {
  const _GroupForm({
    required this.config,
    required this.settings,
    required this.group,
    required this.desktop,
  });
  final ProviderConfig config;
  final SettingsProvider settings;
  final ApiKeyGroup group;
  final bool desktop;
  @override
  State<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends State<_GroupForm> {
  late final _name = TextEditingController(text: widget.group.name);
  late final _rate = TextEditingController(
    text: widget.group.priceRate?.toString(),
  );
  late bool _enabled = widget.group.enabled;
  @override
  void dispose() {
    _name.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cfg = widget.config;
    final id = widget.group.id;
    final count = cfg.models.where((m) => cfg.modelGroupId(m) == id).length;
    final canDelete =
        count == 0 && cfg.apiKeys?.any((k) => k.groupId == id) != true;
    final rate = double.tryParse(_rate.text.trim());
    final valid =
        (_rate.text.trim().isEmpty ||
            (rate != null && rate >= 0 && rate <= 1000)) &&
        (id.isEmpty && _name.text.trim().isEmpty ||
            _validName(l, cfg, _name.text, except: id));

    Future<void> save({bool remove = false}) async {
      final current = widget.settings.getProviderConfig(cfg.id);
      if (remove &&
          (current.apiKeys?.any((k) => k.groupId == id) == true ||
              current.models.any((m) => current.modelGroupId(m) == id))) {
        return;
      }
      final groups = [
        for (final g in current.groupsById.values)
          if (g.id != id)
            g
          else if (!remove)
            ApiKeyGroup(
              id: id,
              name: _name.text.trim(),
              priceRate: rate,
              enabled: _enabled,
            ),
      ];
      await widget.settings.setProviderConfig(
        cfg.id,
        current.copyWith(keyGroups: groups),
      );
      if (context.mounted) Navigator.pop(context, true);
    }

    return AdaptiveForm(
      desktop: widget.desktop,
      title: l.keyGroupSettings,
      actions: FormSheetActions(
        cancelLabel: l.multiKeyPageCancel,
        confirmLabel: l.multiKeyPageSave,
        onCancel: () => Navigator.pop(context),
        onConfirm: valid ? save : null,
      ),
      children: [
        _field(
          l.keyGroupName,
          _name,
          hint: id.isEmpty ? l.keyGroupDefault : null,
          onChanged: (_) => setState(() {}),
        ),
        _field(
          l.providerPricingRateLabel,
          _rate,
          hint: '× ${cfg.priceRate}',
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
        ),
        _hint(context, l.keyGroupRateHint),
        Row(
          children: [
            Expanded(child: Text(l.keyGroupEnabled)),
            IosSwitch(
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
          ],
        ),
        _hint(context, l.keyGroupEnabledHint),
        if (id.isNotEmpty)
          if (!canDelete)
            _hint(context, l.keyGroupInUse(count))
          else
            TextButton(
              onPressed: () => save(remove: true),
              child: Text(
                l.multiKeyPageDelete,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
      ],
    );
  }
}

Future<bool?> suggestKeySplit(
  BuildContext context,
  SettingsProvider settings,
  String providerId,
  KeySplit split, {
  required bool desktop,
}) async {
  final l = AppLocalizations.of(context)!;
  final cfg = settings.getProviderConfig(providerId);
  final signature = keySetSignature(cfg);
  final names = {
    for (final group in cfg.groupsById.values)
      keyGroupLabel(l, group).toLowerCase(),
  };
  final proposed = <String>[];
  for (final bucket in split.buckets.skip(1)) {
    final alias = bucket.keys.first.name?.trim() ?? '';
    final base = alias.isEmpty ? 'Key ${proposed.length + 2}' : alias;
    var name = base;
    for (var n = 2; !names.add(name.toLowerCase()); n++) {
      name = '$base $n';
    }
    proposed.add(name);
  }
  final accept = await showAdaptiveForm<bool>(
    context,
    desktop: desktop,
    builder: (ctx) => AdaptiveForm(
      desktop: desktop,
      title: l.keyGroupSplitTitle(split.buckets.length),
      actions: FormSheetActions(
        cancelLabel: l.keyGroupKeep,
        confirmLabel: l.keyGroupSplit,
        onCancel: () => Navigator.pop(ctx, false),
        onConfirm: () => Navigator.pop(ctx, true),
      ),
      children: [
        Text(l.keyGroupSplitHint(keyGroupLabel(l, split.group))),
        for (final (i, bucket) in split.buckets.indexed) ...[
          const SizedBox(height: 12),
          Text(
            i == 0 ? keyGroupLabel(l, split.group) : proposed[i - 1],
            style: TextStyle(fontWeight: AppFontWeights.semibold),
          ),
          _hint(ctx, l.keyGroupSummary(bucket.ids.length, bucket.keys.length)),
        ],
      ],
    ),
  );
  final current = settings.getProviderConfig(providerId);
  if (accept == null || keySetSignature(current) != signature) return null;
  await settings.setProviderConfig(
    providerId,
    accept
        ? split.apply(current, proposed)
        : current.copyWith(dismissedKeySplit: signature),
  );
  return accept;
}

Future<void> testProviderKeys(
  BuildContext context,
  String providerId,
  Iterable<ApiKeyConfig> keys,
  String preferred,
) async {
  final settings = context.read<SettingsProvider>();
  final l = AppLocalizations.of(context)!;
  final missing = await testKeysInGroups(settings, providerId, keys, preferred);
  if (missing.isNotEmpty && context.mounted) {
    showAppSnackBar(
      context,
      message: l.keyGroupNoModel(
        missing.map((g) => keyGroupLabel(l, g)).join(', '),
      ),
      type: NotificationType.warning,
    );
  }
}
