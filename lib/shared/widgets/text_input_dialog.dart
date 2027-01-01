import 'package:flutter/material.dart';

import 'ios_form_text_field.dart';
import 'ios_text_button.dart';
import '../../desktop/widgets/desktop_form_dialog.dart';
import '../../theme/app_font_weights.dart';

/// Owns the controller until the dialog's closing animation is finished.
class TextInputDialog extends StatefulWidget {
  const TextInputDialog({
    super.key,
    required this.title,
    required this.hint,
    required this.submitLabel,
    required this.valid,
    this.initialValue = '',
    this.invalidMessage,
    this.cancelLabel,
    this.keyboardType,
    this.secret = false,
  });
  final String title;
  final String hint;
  final String submitLabel;
  final String initialValue;
  final String? invalidMessage;
  final String? cancelLabel;
  final TextInputType? keyboardType;
  final bool secret;
  final bool Function(String) valid;

  @override
  State<TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<TextInputDialog> {
  late final controller = TextEditingController(text: widget.initialValue);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  String get _value => widget.secret ? controller.text : controller.text.trim();

  void _submit() {
    final value = _value;
    if (widget.valid(value)) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final valid = widget.valid(_value);
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      padding: MediaQuery.viewInsetsOf(context) + const EdgeInsets.all(24),
      child: DesktopFormDialog(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: AppFontWeights.emphasis,
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: IosFormTextField(
                  label: '',
                  controller: controller,
                  hintText: widget.hint,
                  autofocus: true,
                  keyboardType: widget.keyboardType,
                  obscureText: widget.secret,
                  inlineLabel: false,
                  outerPadding: EdgeInsets.zero,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              if (!valid &&
                  controller.text.isNotEmpty &&
                  widget.invalidMessage != null)
                Text(
                  widget.invalidMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 8),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 8,
                children: [
                  IosTextButton(
                    label:
                        widget.cancelLabel ??
                        MaterialLocalizations.of(context).cancelButtonLabel,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  IosTextButton(
                    label: widget.submitLabel,
                    onPressed: valid ? _submit : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
