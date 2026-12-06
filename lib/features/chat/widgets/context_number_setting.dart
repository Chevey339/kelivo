import 'package:flutter/material.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/responsive/screen_type_helper.dart';
import '../../../shared/widgets/adaptive_form.dart';
import '../../../shared/widgets/form_sheet.dart';
import '../../../shared/widgets/ios_form_text_field.dart';
import '../../../shared/widgets/ios_settings_rows.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/ios_text_button.dart';
import '../../../theme/app_font_weights.dart';
import '../../../utils/platform_utils.dart';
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
    labelMaxLines: PlatformUtils.isMobileTarget ? null : 2,
    subtitleMaxLines: PlatformUtils.isMobileTarget ? null : 1,
    detailText: value?.toString() ?? clearLabel,
    subtitle: value == null ? hint : null,
    onTap: () async {
      final desktop =
          PlatformUtils.isDesktopTarget || ResponsiveHelper.isDesktop(context);
      final result = await showAdaptiveForm<({num? value})>(
        context,
        desktop: desktop,
        builder: (_) => _NumberEditor(setting: this, sheet: !desktop),
      );
      if (result != null) await onChanged(result.value);
    },
  );
}

class _NumberEditor extends StatefulWidget {
  const _NumberEditor({required this.setting, required this.sheet});
  final ContextNumberSetting setting;
  final bool sheet;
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

  ({num? value})? get _result {
    final s = widget.setting;
    final raw = controller.text.trim();
    if (raw.isEmpty) return s.allowEmpty ? (value: null) : null;
    final n = s.decimal ? num.tryParse(raw) : int.tryParse(raw);
    if (n == null ||
        !n.isFinite ||
        n < s.min ||
        (s.max != null && n > s.max!)) {
      return null;
    }
    return (value: n);
  }

  void _save() {
    final result = _result;
    if (result != null) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.setting;
    final l = AppLocalizations.of(context)!;
    final save = _result == null ? null : _save;
    void cancel() => Navigator.pop(context);
    void clear() => Navigator.pop(context, (value: null));
    final keyboard = TextInputType.numberWithOptions(decimal: s.decimal);

    if (widget.sheet) {
      final cs = Theme.of(context).colorScheme;
      return FormSheet(
        title: s.label,
        titleAction: IosIconButton(
          icon: Lucide.X,
          size: 20,
          minSize: 44,
          color: cs.onSurfaceVariant,
          tooltip: l.homePageCancel,
          semanticLabel: l.homePageCancel,
          onTap: cancel,
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        children: [
          Semantics(
            label: s.label,
            child: IosFormTextField(
              label: '',
              controller: controller,
              hintText: s.hint,
              inlineLabel: false,
              outerPadding: EdgeInsets.zero,
              textAlign: TextAlign.start,
              textStyle: TextStyle(
                fontSize: 17,
                height: 1.4,
                fontWeight: AppFontWeights.medium,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              autofocus: true,
              selectAllOnFocus: true,
              keyboardType: keyboard,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
            ),
          ),
          if (s.clearLabel case final label?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: IosTextButton(
                icon: Lucide.RotateCcw,
                label: label,
                color: cs.onSurfaceVariant,
                padding: EdgeInsets.zero,
                onPressed: clear,
              ),
            ),
          const SizedBox(height: 12),
          ContextDialogActionButton(
            label: l.multiKeyPageSave,
            primary: true,
            maxLines: null,
            onTap: save,
          ),
        ],
      );
    }

    return ContextDialog(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IosFormTextField(
              label: s.label,
              controller: controller,
              hintText: s.hint,
              keyboardType: keyboard,
              onChanged: (_) => setState(() {}),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Wrap(
                alignment: WrapAlignment.end,
                children: [
                  if (s.clearLabel case final label?)
                    IosTextButton(label: label, onPressed: clear),
                  IosTextButton(label: l.homePageCancel, onPressed: cancel),
                  IosTextButton(label: l.multiKeyPageSave, onPressed: save),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
