import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/services/provider_balance_service.dart';
import '../../../core/services/quota/query.dart';
import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/ios_switch.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../shared/widgets/option_sheet.dart';
import '../../../shared/widgets/section_card.dart';
import '../../../shared/widgets/snackbar.dart';
import '../../../utils/platform_utils.dart';
import '../../settings/widgets/custom_theme_widgets.dart';
import '../widgets/provider_balance_badge.dart';
import '../widgets/provider_balance_confirmation.dart';
import '../widgets/provider_balance_refresh_settings.dart';
import '../widgets/provider_balance_request_editor.dart';

Future<void> openBalanceSettings(
  BuildContext context,
  ProviderConfig config,
) async {
  final settings = context.read<SettingsProvider>();
  final page = ChangeNotifierProvider.value(
    value: settings,
    child: ProviderBalancePage(
      providerKey: config.id,
      providerDisplayName: config.name,
    ),
  );
  if ((PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context))) {
    await showAppDialog<void>(
      context,
      maxWidth: 560,
      child: SizedBox(height: 620, child: page),
    );
  } else {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
  }
}

class ProviderBalancePage extends StatelessWidget {
  const ProviderBalancePage({
    super.key,
    required this.providerKey,
    required this.providerDisplayName,
  });
  final String providerKey;
  final String providerDisplayName;

  @override
  Widget build(BuildContext context) {
    final desktop =
        (PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context));
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(desktop ? Lucide.X : Lucide.ArrowLeft, size: 22),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(AppLocalizations.of(context)!.providerQuotaTitle),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ProviderBalanceForm(
          providerKey: providerKey,
          providerDisplayName: providerDisplayName,
          desktopRow: desktop
              ? (label, control) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(label),
                    const SizedBox(height: 6),
                    control,
                    const SizedBox(height: 10),
                  ],
                )
              : null,
        ),
      ),
    );
  }
}

class ProviderBalanceForm extends StatefulWidget {
  const ProviderBalanceForm({
    super.key,
    required this.providerKey,
    required this.providerDisplayName,
    this.desktopRow,
  });
  final String providerKey;
  final String providerDisplayName;
  final Widget Function(String, Widget)? desktopRow;

  @override
  State<ProviderBalanceForm> createState() => _ProviderBalanceFormState();
}

class _ProviderBalanceFormState extends State<ProviderBalanceForm> {
  CancelToken? _probe;
  Object? _probeError;
  final _balanceApiPathCtrl = TextEditingController();
  final _balanceResultPathCtrl = TextEditingController();
  final _balanceBodyCtrl = TextEditingController();
  String _balanceMethod = 'GET';
  List<Map<String, String>> _balanceHeaders = [];

  bool _balanceLoading = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    final cfg = settings.getProviderConfig(
      widget.providerKey,
      defaultName: widget.providerDisplayName,
    );
    final defaults = ProviderConfig.defaultsFor(
      widget.providerKey,
      displayName: widget.providerDisplayName,
    );

    _balanceApiPathCtrl.text =
        cfg.balanceApiPath ?? defaults.balanceApiPath ?? '';
    _balanceResultPathCtrl.text =
        cfg.balanceResultPath ?? defaults.balanceResultPath ?? '';
    _balanceMethod = cfg.balanceMethod;
    _balanceHeaders = cfg.balanceHeaders;
    _balanceBodyCtrl.text = cfg.balanceBody;
  }

  @override
  void dispose() {
    _probe?.cancel();
    _balanceApiPathCtrl.dispose();
    _balanceResultPathCtrl.dispose();
    _balanceBodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final cfg = context.watch<SettingsProvider>().getProviderConfig(
      widget.providerKey,
      defaultName: widget.providerDisplayName,
    );
    final fal = cfg.isFal;
    final custom =
        cfg.balanceEnabled &&
        cfg.balanceMode == BalanceMode.custom &&
        !cfg.isOAuth;
    final desktop = widget.desktopRow != null;
    final automatic = cfg.quotaVendor != null || cfg.isOAuth;
    final relay = !automatic && !fal;
    final mode = cfg.balanceMode;
    final subtitle = TextStyle(fontSize: 12, color: cs.onSurfaceVariant);
    final method = mode.relay
        ? switch (mode) {
            BalanceMode.sub2api => 'Sub2API',
            BalanceMode.newApi => 'New API',
            _ => 'OpenAI Billing',
          }
        : cfg.quotaVendor?.title;
    final base = Uri.tryParse(cfg.baseUrl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canQueryUsage(cfg) && !custom) ...[
          SectionCard(
            padding: const EdgeInsets.all(14),
            child: ProviderQuotaDetail(providerKey: cfg.id),
          ),
          const SizedBox(height: 12),
        ],
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _switchRow(
                title: l10n.providerQuotaEnable,
                value: cfg.balanceEnabled,
                onChanged: (enabled) => _changeMode(
                  enabled && !automatic && mode == BalanceMode.automatic
                      ? BalanceMode.custom
                      : mode,
                  disabled: !enabled,
                ),
              ),
              Text(l10n.providerQuotaEnableHint, style: subtitle),
              const SizedBox(height: 10),
              ProviderBalanceRefreshSettings(
                providerKey: widget.providerKey,
                providerDisplayName: widget.providerDisplayName,
                desktopRow: widget.desktopRow,
              ),
            ],
          ),
        ),
        if (!cfg.isOAuth && !fal && !cfg.balanceDisabled) ...[
          const SizedBox(height: 12),
          SectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                balanceChoice<BalanceMode>(
                  context,
                  desktopRow: widget.desktopRow,
                  label: l10n.providerQuotaMethod,
                  value: mode,
                  options: [
                    OptionSheetItem(
                      value: mode.relay ? mode : BalanceMode.automatic,
                      label: method == null
                          ? l10n.providerQuotaDetect
                          : l10n.providerQuotaAutomatic(method),
                    ),
                    OptionSheetItem(
                      value: BalanceMode.custom,
                      label: l10n.providerQuotaCustom,
                    ),
                  ],
                  onSelected: _changeMode,
                ),
                if (!custom && base != null && cfg.balanceEnabled)
                  Text(
                    l10n.providerQuotaHost(
                      cfg.quotaVendor?.endpoint(base).host ?? base.host,
                    ),
                    style: subtitle,
                  ),
                if (relay && !custom) ...[
                  if (!mode.relay)
                    Text(
                      _probeError == null
                          ? l10n.providerQuotaUnknown
                          : quotaError(context, _probeError!),
                      style: subtitle,
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      IosTextButton(
                        label: _probe == null
                            ? l10n.providerQuotaDetect
                            : l10n.providerDetailPageBalanceQuerying,
                        padding: EdgeInsets.zero,
                        onPressed: _probe == null ? () => _detect(cfg) : null,
                      ),
                      if (_probeError != null &&
                          base != null &&
                          base.scheme == 'https' &&
                          base.host.isNotEmpty)
                        IosTextButton(
                          label: l10n.providerQuotaVisit,
                          onPressed: () => launchUrl(Uri.parse(base.origin)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (custom) ...[
          const SizedBox(height: 12),
          if (!fal)
            _inputRow(
              context,
              label: l10n.providerDetailPageBalanceApiPathLabel,
              child: TextField(
                key: const ValueKey('provider-balance-api-path'),
                controller: _balanceApiPathCtrl,
                onChanged: (_) {
                  if (!_balanceApiPathCtrl.value.composing.isValid) {
                    _saveBalance();
                  }
                },
                decoration: _balanceInputDecoration(context),
              ),
            ),
          const SizedBox(height: 12),
          ProviderBalanceRequestEditor(
            fal: fal,
            method: _balanceMethod,
            headers: _balanceHeaders,
            bodyController: _balanceBodyCtrl,
            onMethodChanged: (value) {
              setState(() => _balanceMethod = value);
              _saveBalance();
            },
            onHeadersChanged: (headers) async {
              setState(() => _balanceHeaders = headers);
              await _saveBalance();
            },
            onBodyChanged: (_) => _saveBalance(),
          ),
          const SizedBox(height: 12),
          if (!fal)
            _inputRow(
              context,
              label: l10n.providerDetailPageBalanceResultPathLabel,
              child: TextField(
                key: const ValueKey('provider-balance-result-path'),
                controller: _balanceResultPathCtrl,
                onChanged: (_) {
                  if (!_balanceResultPathCtrl.value.composing.isValid) {
                    _saveBalance();
                  }
                },
                decoration: _balanceInputDecoration(context).copyWith(
                  helperText: l10n.providerDetailPageBalanceResultPathHint(
                    'data.quota / 500000',
                  ),
                  helperMaxLines: 3,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ProviderBalanceBadge(
                  providerKey: widget.providerKey,
                  displayName: widget.providerDisplayName,
                  color: cs.primary,
                  showManualResultWhenDisabled: true,
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: desktop
                    ? l10n.providerDetailPageBalanceQueryButton
                    : '',
                child: IosTextButton(
                  icon: Lucide.RefreshCw,
                  fontSize: 13,
                  label: _balanceLoading
                      ? l10n.providerDetailPageBalanceQuerying
                      : l10n.providerDetailPageBalanceQueryButton,
                  onPressed: _balanceLoading ? null : _queryBalance,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ProviderBalanceResetButton(onConfirmed: _resetBalanceDefaults),
        ],
      ],
    );
  }

  ProviderConfig _current(SettingsProvider settings) =>
      settings.getProviderConfig(
        widget.providerKey,
        defaultName: widget.providerDisplayName,
      );

  Future<void> _changeMode(BalanceMode mode, {bool disabled = false}) async {
    _probe?.cancel();
    final settings = context.read<SettingsProvider>();
    await settings.setProviderConfig(
      widget.providerKey,
      _current(settings).copyWith(balanceMode: mode, balanceDisabled: disabled),
    );
  }

  Future<void> _detect(ProviderConfig config) async {
    final settings = context.read<SettingsProvider>();
    final token = CancelToken();
    setState(() {
      _probe = token;
      _probeError = null;
    });
    try {
      if (ProviderBalanceService.effectiveApiKey(config).trim().isEmpty) {
        throw const QuotaException(QuotaFailure.invalidKey);
      }
      final result = await detectRelay(config, token);
      if (!mounted ||
          token.isCancelled ||
          !identical(config, _current(settings))) {
        return;
      }
      final saved = config.copyWith(balanceMode: result.mode);
      await settings.setProviderConfig(widget.providerKey, saved);
      if (mounted &&
          !token.isCancelled &&
          identical(saved, _current(settings))) {
        settings.balanceRefresh
            .forProvider(widget.providerKey)
            .acceptDetection(result.usage);
      }
    } catch (error) {
      if (mounted && !token.isCancelled) _probeError = error;
    } finally {
      if (mounted) setState(() => _probe = null);
    }
  }

  Widget _switchRow({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(child: Text(title, style: TextStyle(fontSize: 15))),
        IosSwitch(
          key: const ValueKey('provider-balance-enabled'),
          value: value,
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _inputRow(
    BuildContext context, {
    required String label,
    required Widget child,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: cs.onSurface.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }

  Future<ProviderConfig> _saveBalance({bool resetRefresh = false}) async {
    final settings = context.read<SettingsProvider>();
    final old = _current(settings);
    final saved = old.copyWith(
      balanceDisabled: false,
      balanceMode: resetRefresh
          ? ProviderConfig.defaultsFor(widget.providerKey).balanceMode
          : BalanceMode.custom,
      balanceApiPath: _balanceApiPathCtrl.text.trim(),
      balanceResultPath: _balanceResultPathCtrl.text.trim(),
      balanceMethod: _balanceMethod,
      balanceHeaders: _balanceHeaders,
      balanceBody: _balanceBodyCtrl.text,
      balanceRefreshInterval: resetRefresh ? null : old.balanceRefreshInterval,
      balanceRefreshOnReply: resetRefresh ? null : old.balanceRefreshOnReply,
    );
    await settings.setProviderConfig(widget.providerKey, saved);
    return saved;
  }

  Future<void> _queryBalance() async {
    if (_balanceLoading) return;
    final pageContext = context;
    final settings = context.read<SettingsProvider>();
    setState(() => _balanceLoading = true);
    try {
      final config = await _saveBalance();
      if (!pageContext.mounted || !identical(config, _current(settings))) {
        return;
      }
      if (settings.needsBalanceApproval(config)) {
        final l = AppLocalizations.of(pageContext)!;
        final confirmed = await showBalanceConfirmation(
          pageContext,
          title: l.providerBalanceGatewayTitle,
          message: l.providerBalanceGatewayMessage(
            config.balanceGateway!.origin,
          ),
          confirmLabel: l.providerBalanceGatewayAllow,
        );
        if (!confirmed || !pageContext.mounted) return;
        final approved = await settings.approveBalanceGateway(config);
        if (!approved || !pageContext.mounted) return;
      }
      final value = await settings.balanceRefresh
          .forProvider(widget.providerKey)
          .query();
      if (!pageContext.mounted) return;
      final l10n = AppLocalizations.of(pageContext)!;
      showAppSnackBar(
        pageContext,
        message: l10n.providerDetailPageBalanceResult(value.balance!.display),
        type: NotificationType.success,
      );
    } catch (e) {
      if (!pageContext.mounted) return;
      showAppSnackBar(
        pageContext,
        message: quotaError(pageContext, e),
        type: NotificationType.error,
      );
    } finally {
      if (mounted) setState(() => _balanceLoading = false);
    }
  }

  Future<void> _resetBalanceDefaults() async {
    final defaults = ProviderConfig.defaultsFor(
      widget.providerKey,
      displayName: widget.providerDisplayName,
    );
    setState(() {
      _balanceApiPathCtrl.text = defaults.balanceApiPath ?? '';
      _balanceResultPathCtrl.text = defaults.balanceResultPath ?? '';
      _balanceMethod = defaults.balanceMethod;
      _balanceHeaders = defaults.balanceHeaders;
      _balanceBodyCtrl.text = defaults.balanceBody;
    });
    await _saveBalance(resetRefresh: true);
  }
}

InputDecoration _balanceInputDecoration(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: context.appColors.surfaceFill,
    hintStyle: TextStyle(
      fontSize: 14,
      color: cs.onSurface.withValues(alpha: 0.5),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.outlineVariant.withValues(alpha: 0.12),
        width: 0.6,
      ),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.outlineVariant.withValues(alpha: 0.12),
        width: 0.6,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(
        color: cs.primary.withValues(alpha: 0.35),
        width: 0.8,
      ),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  );
}
