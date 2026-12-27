import 'dart:convert';
import '../../../core/services/api_key_manager.dart';
import '../../../l10n/app_localizations.dart';

/// Extracts the status line while preserving useful non-HTTP failures.
class ProviderTestFailure {
  ProviderTestFailure(Object error, [AppLocalizations? l]) {
    final text = error is KeyGroupUnavailable && l != null
        ? l.keyGroupUnavailable(
            error.group.isEmpty ? l.keyGroupDefault : error.group,
          )
        : error.toString();
    final match = RegExp(r'HTTP\s+(\d{3})(?:\s+([^:\r\n]+))?').firstMatch(text);
    statusCode = int.tryParse(match?.group(1) ?? '');
    final reason = match?.group(2)?.trim();
    summary = statusCode == null
        ? text
        : '$statusCode${reason == null || reason.isEmpty ? '' : ' $reason'}';
    detail = statusCode == null ? null : text;
  }
  late final int? statusCode;
  late final String summary;
  late final String? detail;

  // A provider's actual error message is more useful in the row than a
  // generic HTTP reason phrase. The original response remains expandable.
  late final String inlineReason = _inlineReason();

  String _inlineReason() {
    final raw = detail;
    if (raw == null) return summary;
    final start = raw.indexOf('{');
    if (start < 0) return summary;
    try {
      final body = jsonDecode(raw.substring(start));
      final message = switch (body) {
        {'error': {'message': final String value}} => value,
        {'message': final String value} => value,
        {'error': final String value} => value,
        _ => '',
      };
      if (message.trim().isNotEmpty) return '$statusCode · ${message.trim()}';
    } on FormatException {
      // Non-JSON error responses still have a status line.
    }
    return summary;
  }
}
