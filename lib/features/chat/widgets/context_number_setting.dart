import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_text_button.dart';
import 'context_dialog.dart';

/// Blank input clears optional values. A cancelled dialog never changes a preference.
class ContextNumberSetting extends StatelessWidget {
  const ContextNumberSetting({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    this.max,
    this.allowEmpty = false,
    this.decimal = false,
    this.hint,
    this.clearLabel,
    required this.onChanged,
  });
  final String label;
  final num? value, max;
  final num min;
  final bool allowEmpty, decimal;
  final String? hint;
  final String? clearLabel;
  final Future<void> Function(num?) onChanged;
  @override
  Widget build(BuildContext context) => IosNavRow(
    label: label,
    labelMaxLines: 2,
    detailText: value?.toString() ?? clearLabel,
    subtitle: value == null ? hint : null,
    onTap: () async {
      final result = await showDialog<({num? value})>(
        context: context,
        builder: (_) => _NumberEditor(setting: this),
      );
      if (result != null) await onChanged(result.value);
    },
  );
}

class _NumberEditor extends StatefulWidget {
  const _NumberEditor({required this.setting});
  final ContextNumberSetting setting;
  @override
  State<_NumberEditor> createState() => _NumberEditorState();
}

class _NumberEditorState extends State<_NumberEditor> {
  late final controller = TextEditingController(
    text: widget.setting.value?.toString() ?? '',
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.setting;
    final raw = controller.text.trim();
    final n = s.decimal ? num.tryParse(raw) : int.tryParse(raw);
    final valid =
        raw.isEmpty && s.allowEmpty ||
        n != null && n.isFinite && n >= s.min && (s.max == null || n <= s.max!);
    final l = AppLocalizations.of(context)!;
    return ContextDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosFormTextField(
            label: s.label,
            controller: controller,
            hintText: s.hint,
            keyboardType: TextInputType.numberWithOptions(decimal: s.decimal),
            onChanged: (_) => setState(() {}),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              alignment: WrapAlignment.end,
              children: [
                if (s.clearLabel case final label?)
                  IosTextButton(
                    label: label,
                    onPressed: () => Navigator.pop(context, (value: null)),
                  ),
                IosTextButton(
                  label: l.homePageCancel,
                  onPressed: () => Navigator.pop(context),
                ),
                IosTextButton(
                  label: l.multiKeyPageSave,
                  onPressed: !valid
                      ? null
                      : () => Navigator.pop(context, (value: n)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
