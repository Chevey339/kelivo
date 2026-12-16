import 'package:flutter/services.dart';

// Match the whole edit so pasting a decimal can never join its two parts.
final _decimal = RegExp(r'^\d{0,3}(?:[.,]\d{0,2})?$');
final fontSizeInputFormatter = TextInputFormatter.withFunction(
  (oldValue, newValue) =>
      _decimal.hasMatch(newValue.text) ? newValue : oldValue,
);

double? parseFontSize(String text) =>
    _decimal.hasMatch(text) ? double.tryParse(text.replaceAll(',', '.')) : null;

String formatFontSize(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
