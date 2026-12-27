import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../core/models/api_keys.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../desktop/multi_key_dialog.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../model/widgets/model_select_sheet.dart';
import '../widgets/key_group_forms.dart';
import '../widgets/provider_key_list.dart';

class MultiKeyManagerPage extends StatefulWidget {
  const MultiKeyManagerPage({
    super.key,
    required this.providerKey,
    required this.providerDisplayName,
    this.desktop = false,
  });
  final String providerKey;
  final String providerDisplayName;
  final bool desktop;

  @override
  State<MultiKeyManagerPage> createState() => _MultiKeyManagerPageState();
}

class _MultiKeyManagerPageState extends State<MultiKeyManagerPage> {
  String? _detectModelId;
  bool _detecting = false;
  String? _testingKeyId;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cfg = context.select<SettingsProvider, ProviderConfig>(
      (settings) => settings.getProviderConfig(
        widget.providerKey,
        defaultName: widget.providerDisplayName,
      ),
    );
    final strategy =
        cfg.keyManagement?.strategy ?? LoadBalanceStrategy.roundRobin;
    final list = ProviderKeyList(
      config: cfg,
      desktop: widget.desktop,
      testingKeyId: _testingKeyId,
      onTest: _onTestSingleKey,
      onToggle: _toggleKey,
      onEdit: _editKey,
      onDelete: _deleteKey,
      header: widget.desktop ? null : _summary(l, cfg, strategy),
    );
    final size = widget.desktop ? 18.0 : 21.0;
    final actions = [
      IosIconButton(
        icon: LucideIcons.trash2,
        size: size,
        minSize: 36,
        tooltip: l.multiKeyPageDeleteErrorsTooltip,
        onTap: _onDeleteAllErrorKeys,
      ),
      if (_detecting)
        const SizedBox.square(
          dimension: 36,
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        )
      else
        IosIconButton(
          icon: LucideIcons.heartPulse,
          size: size,
          minSize: 36,
          tooltip: l.multiKeyPageDetect,
          onTap: _onDetect,
          onLongPress: _onPickDetectModel,
        ),
    ];
    if (widget.desktop) {
      return DesktopMultiKeyDialog(
        actions: actions,
        strategy: strategy,
        onStrategyChanged: _saveStrategy,
        onAdd: _onAddKeys,
        child: list,
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IosIconButton(
          icon: LucideIcons.arrowLeft,
          tooltip: l.settingsPageBackButton,
          onTap: () => Navigator.of(context).maybePop(),
        ),
        title: Text(l.multiKeyPageTitle),
        actions: [
          ...actions,
          IosIconButton(
            icon: LucideIcons.plus,
            size: size,
            minSize: 36,
            tooltip: l.multiKeyPageAdd,
            onTap: _onAddKeys,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: list,
    );
  }

  Widget _summary(
    AppLocalizations l,
    ProviderConfig cfg,
    LoadBalanceStrategy strategy,
  ) {
    final keys = cfg.apiKeys ?? const <ApiKeyConfig>[];
    final normal = keys.where((k) => k.status == ApiKeyStatus.active).length;
    final errors = keys.where((k) => k.status == ApiKeyStatus.error).length;
    return SectionCard(
      children: [
        IosNavRow(
          label: l.multiKeyPageTotal,
          detailText: keys.length.toString(),
        ),
        IosNavRow(label: l.multiKeyPageNormal, detailText: normal.toString()),
        IosNavRow(label: l.multiKeyPageError, detailText: errors.toString()),
        IosNavRow(
          label: l.multiKeyPageStrategyTitle,
          detailText: keyStrategyLabel(l, strategy),
          onTap: () => _showStrategySheet(strategy),
        ),
      ],
    );
  }

  Future<void> _toggleKey(ApiKeyConfig key, bool enabled) async {
    final settings = context.read<SettingsProvider>();
    final old = settings.getProviderConfig(
      widget.providerKey,
      defaultName: widget.providerDisplayName,
    );
    final list = List<ApiKeyConfig>.from(old.apiKeys ?? const <ApiKeyConfig>[]);
    final idx = list.indexWhere((e) => e.id == key.id);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(
        isEnabled: enabled,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await settings.setProviderConfig(
        widget.providerKey,
        old.copyWith(apiKeys: list),
      );
    }
  }

  Future<void> _deleteKey(ApiKeyConfig k) async {
    final providerKey = widget.providerKey;
    final settings = context.read<SettingsProvider>();
    final old = settings.getProviderConfig(
      providerKey,
      defaultName: widget.providerDisplayName,
    );
    final list = List<ApiKeyConfig>.from(old.apiKeys ?? const <ApiKeyConfig>[]);
    final idx = list.indexWhere((e) => e.id == k.id);
    if (idx < 0) return;
    final removed = list.removeAt(idx);
    final baseUrl = old.baseUrl;
    await settings.setProviderConfig(providerKey, old.copyWith(apiKeys: list));
    if (!mounted || widget.desktop) return;
    showAppSnackBar(
      context,
      message: AppLocalizations.of(
        context,
      )!.multiKeyPageDeleteSnackbarDeletedOne,
      type: NotificationType.info,
      actionLabel: AppLocalizations.of(context)!.multiKeyPageUndo,
      onAction: () async {
        // Re-insert if user taps undo
        final latest = settings.providerConfigs[providerKey];
        if (latest == null || latest.baseUrl != baseUrl || latest.isOAuth) {
          return;
        }
        final cur = List<ApiKeyConfig>.from(
          latest.apiKeys ?? const <ApiKeyConfig>[],
        );
        if (!latest.groupsById.containsKey(removed.groupId) ||
            cur.any((k) => k.id == removed.id || k.key == removed.key)) {
          return;
        }
        final insertIndex = idx <= cur.length ? idx : cur.length;
        cur.insert(insertIndex, removed);
        await settings.setProviderConfig(
          providerKey,
          latest.copyWith(apiKeys: cur),
        );
        if (!mounted) return;
        showAppSnackBar(
          context,
          message: AppLocalizations.of(context)!.multiKeyPageUndoRestored,
          type: NotificationType.success,
          duration: const Duration(seconds: 2),
        );
      },
    );
  }

  Future<void> _editKey(ApiKeyConfig k) async {
    await editProviderKeys(
      context,
      widget.providerKey,
      desktop: widget.desktop,
      key: k,
    );
  }

  Future<void> _onAddKeys() async {
    final added = await editProviderKeys(
      context,
      widget.providerKey,
      desktop: widget.desktop,
    );
    if (!mounted || added == null || added.isEmpty) return;
    await testProviderKeys(
      context,
      widget.providerKey,
      added,
      _detectModelId ?? '',
    );
  }

  Future<void> _onTestSingleKey(ApiKeyConfig key) async {
    if (_detecting || _testingKeyId != null) return;
    setState(() => _testingKeyId = key.id);
    try {
      await testProviderKeys(context, widget.providerKey, [
        key,
      ], _detectModelId ?? '');
    } finally {
      if (mounted) setState(() => _testingKeyId = null);
    }
  }

  Future<void> _onDetect() async {
    if (_detecting) return;
    final settings = context.read<SettingsProvider>();
    final cfg = settings.getProviderConfig(
      widget.providerKey,
      defaultName: widget.providerDisplayName,
    );
    setState(() => _detecting = true);
    try {
      await testProviderKeys(
        context,
        widget.providerKey,
        cfg.apiKeys ?? const [],
        _detectModelId ?? '',
      );
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<void> _onPickDetectModel() async {
    final sel = await showModelSelector(
      context,
      limitProviderKey: widget.providerKey,
      initialProviderKey: _detectModelId == null ? null : widget.providerKey,
      initialModelId: _detectModelId,
    );
    if (mounted && sel != null) {
      setState(() => _detectModelId = sel.modelId);
    }
  }

  Future<void> _onDeleteAllErrorKeys() async {
    final settings = context.read<SettingsProvider>();
    final providerKey = widget.providerKey;
    final cfg = settings.getProviderConfig(providerKey);
    final errors = {
      for (final key in cfg.apiKeys ?? const <ApiKeyConfig>[])
        if (key.status == ApiKeyStatus.error) (key.id, key.key, key.groupId),
    };
    if (errors.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(l10n.multiKeyPageDeleteErrorsConfirmTitle),
          content: Text(l10n.multiKeyPageDeleteErrorsConfirmContent),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.multiKeyPageCancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: TextButton.styleFrom(foregroundColor: cs.error),
              child: Text(l10n.multiKeyPageDelete),
            ),
          ],
        );
      },
    );
    if (!mounted || ok != true) return;
    // A connection test or edit can finish while the confirmation is open.
    final current = settings.providerConfigs[providerKey];
    if (current == null || current.baseUrl != cfg.baseUrl || current.isOAuth) {
      return;
    }
    final keys = current.apiKeys ?? const <ApiKeyConfig>[];
    final remaining = keys
        .where(
          (key) =>
              key.status != ApiKeyStatus.error ||
              !errors.contains((key.id, key.key, key.groupId)),
        )
        .toList();
    final removed = keys.length - remaining.length;
    if (removed == 0) return;
    await settings.setProviderConfig(
      providerKey,
      current.copyWith(apiKeys: remaining),
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      message: l10n.multiKeyPageDeletedErrorsSnackbar(removed),
      type: NotificationType.success,
    );
  }

  Future<void> _showStrategySheet(LoadBalanceStrategy current) {
    final l = AppLocalizations.of(context)!;
    return showMobileActionSheet(
      context,
      title: l.multiKeyPageStrategyTitle,
      items: [
        for (final strategy in keyStrategies)
          ActionSheetItem(
            label: keyStrategyLabel(l, strategy),
            checked: current == strategy,
            onTap: () => _saveStrategy(strategy),
          ),
      ],
    );
  }

  Future<void> _saveStrategy(LoadBalanceStrategy strategy) async {
    final settings = context.read<SettingsProvider>();
    final config = settings.getProviderConfig(
      widget.providerKey,
      defaultName: widget.providerDisplayName,
    );
    final management = config.keyManagement ?? const KeyManagementConfig();
    if (management.strategy == strategy) return;
    await settings.setProviderConfig(
      widget.providerKey,
      config.copyWith(keyManagement: management.copyWith(strategy: strategy)),
    );
  }
}
