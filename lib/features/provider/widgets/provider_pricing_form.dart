import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../utils/platform_utils.dart';
import '../../../theme/app_font_weights.dart';
import '../../stats/utils/stats_format.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';

/// Edits what a provider bills against the models' list prices: a dialog on
/// desktop, a sheet on a phone.
Future<void> showProviderPricing(
  BuildContext context, {
  required String providerKey,
}) => showAdaptiveForm<void>(
  context,
  desktop: PlatformUtils.isDesktopTarget,
  builder: (_) => ProviderPricingForm(providerKey: providerKey),
);

/// The provider page's entry to the pricing form, showing what is set.
class ProviderPricingRow extends StatelessWidget {
  const ProviderPricingRow({super.key, required this.providerKey});

  final String providerKey;

  @override
  Widget build(BuildContext context) {
    final config = context.watch<SettingsProvider>().getProviderConfig(
      providerKey,
    );
    final topUp = config.topUpRate;
    final summary = [
      if (config.priceRate != 1) '× ${_trimmed(config.priceRate)}',
      if (topUp != null && config.topUpCurrency != null)
        '${statsCurrencySymbol(config.topUpCurrency!).trim()}${_trimmed(topUp)}',
    ].join(' · ');
    return IosNavRow(
      label: AppLocalizations.of(context)!.providerPricingEntry,
      detailText: summary.isEmpty ? null : summary,
      onTap: () => showProviderPricing(context, providerKey: providerKey),
    );
  }
}

String _trimmed(double value) =>
    value.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');

class ProviderPricingForm extends StatefulWidget {
  const ProviderPricingForm({super.key, required this.providerKey});

  final String providerKey;

  @override
  State<ProviderPricingForm> createState() => _ProviderPricingFormState();
}

class _ProviderPricingFormState extends State<ProviderPricingForm> {
  late final TextEditingController _rate;
  late final TextEditingController _topUp;

  /// The currency the top-up rate is in. A saved rate keeps the currency it
  /// was entered in; a new one is in the display currency.
  late final String _topUpCurrency;

  @override
  void initState() {
    super.initState();
    final settings = context.read<SettingsProvider>();
    final config = settings.getProviderConfig(widget.providerKey);
    _topUpCurrency =
        (config.topUpRate == null ? null : config.topUpCurrency) ??
        settings.usageCurrency.display;
    _rate = TextEditingController(text: _trimmed(config.priceRate));
    _topUp = TextEditingController(
      text: config.topUpRate == null ? '' : _trimmed(config.topUpRate!),
    );
  }

  @override
  void dispose() {
    _rate.dispose();
    _topUp.dispose();
    super.dispose();
  }

  /// The multiplier, or null while the field does not hold a usable one.
  double? get _rateValue {
    final value = double.tryParse(_rate.text.trim());
    return value != null && value >= 0 && value <= 1000 ? value : null;
  }

  /// The top-up rate; null when empty, NaN while it is not a usable number.
  double? get _topUpValue {
    final text = _topUp.text.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    return value != null && value > 0 && value <= 1000 ? value : double.nan;
  }

  bool get _valid => _rateValue != null && _topUpValue?.isNaN != true;

  Future<void> _save() async {
    final settings = context.read<SettingsProvider>();
    final config = settings.getProviderConfig(widget.providerKey);
    await settings.setProviderConfig(
      widget.providerKey,
      config.copyWith(
        priceRate: _rateValue,
        topUpRate: _topUpValue,
        topUpCurrency: _topUpValue == null ? null : _topUpCurrency,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.watch<SettingsProvider>();
    final config = settings.getProviderConfig(widget.providerKey);
    final symbol = statsCurrencySymbol(_topUpCurrency).trim();
    return AdaptiveForm(
      desktop: PlatformUtils.isDesktopTarget,
      title: l10n.providerPricingTitle(config.name),
      actions: FormSheetActions(
        cancelLabel: l10n.statsPageCustomRangeCancel,
        confirmLabel: l10n.statsPageCustomRangeApply,
        onCancel: () => Navigator.of(context).pop(),
        onConfirm: _valid ? _save : null,
      ),
      children: [
        IosFormTextField(
          key: const ValueKey('provider-pricing-rate'),
          label: l10n.providerPricingRateLabel,
          controller: _rate,
          inlineLabel: false,
          outerPadding: EdgeInsets.zero,
          textAlign: TextAlign.start,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          suffix: IosFormAffix(l10n.providerPricingRateSuffix),
          suffixIconConstraints: IosFormAffix.constraints,
          onChanged: (_) => setState(() {}),
        ),
        _Hint(l10n.providerPricingRateHint),
        const SizedBox(height: 16),
        IosFormTextField(
          key: const ValueKey('provider-pricing-top-up'),
          label: l10n.providerPricingTopUpLabel,
          controller: _topUp,
          inlineLabel: false,
          outerPadding: EdgeInsets.zero,
          textAlign: TextAlign.start,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefix: IosFormAffix(symbol),
          suffix: IosFormAffix(l10n.providerPricingTopUpSuffix),
          suffixIconConstraints: IosFormAffix.constraints,
          onChanged: (_) => setState(() {}),
        ),
        _Hint(l10n.providerPricingTopUpHint),
        const SizedBox(height: 16),
        _Example(
          priceRate: _rateValue,
          topUpRate: _topUpValue,
          topUpCurrency: _topUpCurrency,
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: 0.62),
          ),
        ),
      ),
    );
  }
}

/// Shows the arithmetic on a model listed at 1.00 per million tokens, so the
/// two fields can be checked against a bill.
class _Example extends StatelessWidget {
  const _Example({
    required this.priceRate,
    required this.topUpRate,
    required this.topUpCurrency,
  });

  final double? priceRate;
  final double? topUpRate;
  final String topUpCurrency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final rate = priceRate;
    final topUp = topUpRate;
    if (rate == null || topUp?.isNaN == true) return const SizedBox.shrink();
    final sub = TextStyle(
      fontSize: 12,
      color: cs.onSurface.withValues(alpha: 0.62),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final strong = TextStyle(
      fontSize: 13,
      fontWeight: AppFontWeights.semibold,
      color: cs.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // Two decimals, or up to four when the amount needs them.
    String money(double value, String unit) =>
        '${statsCurrencySymbol(unit)}'
        '${value.toStringAsFixed(4).replaceFirst(RegExp(r'0{1,2}$'), '')}';
    Widget line(String label, String value, {bool total = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: total ? strong : sub)),
          Text(value, style: total ? strong : sub),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.appColors.surfaceCardFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.providerPricingExampleTitle, style: sub),
          const SizedBox(height: 4),
          line(l10n.providerPricingExampleList, money(1, 'USD')),
          line(
            l10n.providerPricingExampleRate(_trimmed(rate)),
            money(rate, 'USD'),
            total: topUp == null,
          ),
          if (topUp != null)
            line(
              l10n.providerPricingExampleTopUp(_trimmed(topUp)),
              money(rate * topUp, topUpCurrency),
              total: true,
            ),
        ],
      ),
    );
  }
}
