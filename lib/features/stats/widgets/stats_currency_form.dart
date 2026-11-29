import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/model_cost.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../utils/platform_utils.dart';
import 'stats_section_card.dart';
import 'stats_segmented.dart';

/// Picks the currency statistics are shown in and its exchange rate.
/// Returns true when the setting changed.
Future<bool?> showStatsCurrencyForm(BuildContext context) =>
    showAdaptiveForm<bool>(
      context,
      desktop: PlatformUtils.isDesktopTarget,
      builder: (_) => const _CurrencyForm(),
    );

class _CurrencyForm extends StatefulWidget {
  const _CurrencyForm();

  @override
  State<_CurrencyForm> createState() => _CurrencyFormState();
}

class _CurrencyFormState extends State<_CurrencyForm> {
  late String _display;
  late final TextEditingController _rate;

  @override
  void initState() {
    super.initState();
    final current = context.read<SettingsProvider>().usageCurrency;
    _display = current.display;
    _rate = TextEditingController(text: current.cnyPerUsd?.toString() ?? '');
  }

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  /// Null when empty, NaN while the text is not a usable rate.
  double? get _rateValue {
    final text = _rate.text.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    return value != null && value > 0 && value <= 100000 ? value : double.nan;
  }

  Future<void> _save() async {
    await context.read<SettingsProvider>().setUsageCurrency(
      UsageCurrency(display: _display, cnyPerUsd: _rateValue),
    );
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdaptiveForm(
      desktop: PlatformUtils.isDesktopTarget,
      title: l10n.statsPageCurrencyTitle,
      actions: FormSheetActions(
        cancelLabel: l10n.statsPageCustomRangeCancel,
        confirmLabel: l10n.statsPageCustomRangeApply,
        onCancel: () => Navigator.of(context).pop(),
        onConfirm: _rateValue?.isNaN == true ? null : _save,
      ),
      children: [
        StatsSegmented<String>(
          values: UsageCurrency.supported,
          selected: _display,
          labelOf: (value) => value,
          onChanged: (value) => setState(() => _display = value),
          expand: true,
        ),
        const SizedBox(height: 16),
        IosFormTextField(
          key: const ValueKey('stats-currency-rate'),
          label: l10n.statsPageCurrencyRateLabel,
          controller: _rate,
          inlineLabel: false,
          outerPadding: EdgeInsets.zero,
          textAlign: TextAlign.start,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          prefix: const IosFormAffix(r'$1 = ¥'),
          onChanged: (_) => setState(() {}),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l10n.statsPageCurrencyRateHint,
              style: statsSubStyle(context),
            ),
          ),
        ),
      ],
    );
  }
}
