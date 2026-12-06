import 'dart:convert';
import 'dart:io';

import '../../../utils/utf16_safe_cut.dart';

import 'package:http/http.dart' as http;

/// Keep the provider's retry verdict when converting an HTTP error response.
class ProviderHttpException extends HttpException {
  ProviderHttpException(http.BaseResponse response, String body)
    : statusCode = response.statusCode,
      headers = Map.unmodifiable(response.headers),
      bodyReadError = null,
      super('HTTP ${response.statusCode}: $body');

  ProviderHttpException.bodyReadFailure(
    this.statusCode,
    Map<String, String> headers,
    Object error,
  ) : headers = Map.unmodifiable(headers),
      bodyReadError = error,
      super('HTTP $statusCode: $error');

  final int statusCode;
  final Map<String, String> headers;

  /// Preserve network retry/cancellation policy when the error body itself
  /// failed, while retaining the HTTP response's explicit no-retry verdict.
  final Object? bodyReadError;

  bool get prohibitsRetry => headers.entries.any(
    (entry) =>
        entry.key.toLowerCase() == 'x-should-retry' &&
        entry.value.trim().toLowerCase() == 'false',
  );
}

// An oversized or interrupted JSON response may end in the middle of a field.
// Read a quoted scalar without requiring the rest of the document to parse.
final _partialMessage = RegExp(
  r'"(?:readableMessage|error_description|error_msg|errMsg|message|msg|detail|error)"\s*:\s*"((?:[^"\\]|\\.)*)"',
);
final _partialCode = RegExp(r'"(?:code|type)"\s*:\s*"((?:[^"\\]|\\.)*)"');

String? _errorMessage(Object? value, [int depth = 0]) {
  if (value is String) return value.trim().isEmpty ? null : value.trim();
  if (depth >= 5) return null;
  if (value is List) {
    for (final item in value.take(4)) {
      final reason = _errorMessage(item, depth + 1);
      if (reason != null) return reason;
    }
  }
  if (value is Map) {
    for (final key in const [
      'readableMessage',
      'error_description',
      'error_msg',
      'errMsg',
      'message',
      'msg',
      'detail',
      'error',
      'errors',
      'response',
      'code',
      'type',
    ]) {
      final reason = _errorMessage(value[key], depth + 1);
      if (reason != null) return reason;
    }
  }
  return null;
}

/// Returns only an explicit reason found in a provider JSON error.
String? providerJsonErrorReason(String trimmed) {
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    try {
      final reason = _errorMessage(jsonDecode(trimmed));
      if (reason != null) return reason;
    } on FormatException {
      final match =
          _partialMessage.firstMatch(trimmed) ??
          _partialCode.firstMatch(trimmed);
      if (match != null) {
        final value = match[1]!;
        try {
          return (jsonDecode('"$value"') as String).trim();
        } on FormatException {
          return value.trim();
        }
      }
    }
  }
  return null;
}

/// Also accepts plain-text errors from page-reading endpoints.
String fetchErrorDetail(String body) {
  final trimmed = body.trim();
  final reason = providerJsonErrorReason(trimmed);
  if (reason != null) return reason;
  return trimmed.length > 300
      ? '${truncateHeadUtf16Safe(trimmed, 300)}…'
      : trimmed;
}
