import 'dart:convert';

import '../../../utils/utf16_safe_cut.dart';
import '../../models/message_part.dart';
import '../../models/provider_oauth.dart';
import '../../providers/settings_provider.dart';
import '../api/chat_api_helpers.dart'
    show UsageLimitException, usageLimitReset, customHeaders;
import '../api/retry_policy.dart' show httpStatusFromError;
import '../logging/log_redactor.dart';
import '../network/provider_http_exception.dart';

final _emptyBalance = RegExp(
  r'insufficient[_ ](?:account[_ ])?(?:balance|credits)|credit balance is too low|余额不足',
  caseSensitive: false,
);
final _emptyQuota = RegExp(
  r'GoUsageLimitError|usage_limit_reached|insufficient_quota|quota_exceeded|(?:weekly|monthly|5[ -]hour|subscription|usage) (?:usage )?limit (?:has been )?(?:reached|exceeded)|额度已用完',
  caseSensitive: false,
);

/// An ordinary HTTP 429 can be transient and must retain normal retry policy.
bool knownQuotaFailure(Object error) {
  if (error is UsageLimitException) return true;
  if (error is ProviderOAuthException) {
    return error.kind == ProviderOAuthFailure.quotaExceeded;
  }
  final status = httpStatusFromError(error);
  if (status != null && !const {400, 402, 403, 429}.contains(status)) {
    return false;
  }
  final text = error.toString();
  return status == 402 ||
      _emptyQuota.hasMatch(text) ||
      _emptyBalance.hasMatch(text);
}

ProviderQuotaErrorPart? quotaFailurePart(
  Object error,
  ProviderConfig config,
  ProviderUsageSnapshot? usage, {
  String modelId = '',
  Map<String, String>? assistantHeaders,
}) {
  if (!knownQuotaFailure(error)) return null;
  final now = DateTime.now();
  final balance =
      httpStatusFromError(error) == 402 ||
      _emptyBalance.hasMatch(error.toString());
  DateTime? reset = error is UsageLimitException ? error.resetsAt : null;
  if (!balance && error is ProviderHttpException && reset == null) {
    final start = error.message.indexOf('{');
    if (start >= 0) {
      try {
        final body = jsonDecode(error.message.substring(start));
        if (body case {'error': {'resets_at': final num at}}) {
          reset = usageLimitReset(at);
        }
      } on FormatException {
        // A truncated or plain-text rejection can still supply Retry-After.
      }
    }
    final seconds = int.tryParse(error.headers['retry-after'] ?? '');
    if (seconds != null && seconds > 0 && seconds < 31536000) {
      reset ??= now.add(Duration(seconds: seconds));
    }
  }
  // Chat headers can replace the provider credential at three levels.
  // The independent usage probe never applies any of these overrides.
  final overrides = [
    for (final header in customHeaders(
      config,
      modelId,
      assistantHeaders: assistantHeaders,
    ).entries)
      if (const {
        'authorization',
        'api-key',
        'x-api-key',
        'x-goog-api-key',
      }.contains(header.key.toLowerCase()))
        header.value.trim().split(' ').last,
  ];
  final window = overrides.isEmpty ? usage?.tightest : null;
  if (!balance &&
      window?.exhausted == true &&
      window?.resetsAt?.isAfter(now) == true) {
    reset ??= window?.resetsAt;
  }
  String raw = error.toString();
  for (final key in [
    config.apiKey,
    ...overrides,
    ?config.oauthCredentials?.accessToken,
    ?config.oauthCredentials?.refreshToken,
    for (final row in config.apiKeys ?? const []) row.key,
  ]) {
    if (key.isNotEmpty && raw.contains(key)) raw = raw.replaceAll(key, '***');
  }
  return ProviderQuotaErrorPart(
    providerName: config.name.isEmpty ? config.id : config.name,
    balance: balance,
    resetsAt: reset,
    raw: truncateHeadUtf16Safe(LogRedactor.redactText(raw), 2048),
  );
}
