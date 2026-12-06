import '../../../core/models/provider_oauth.dart';
import '../../../l10n/app_localizations.dart';

String oauthFailureSummary(AppLocalizations l, ProviderOAuthException error) {
  final transportSummary = switch (error.transportFailure) {
    ProviderOAuthTransportFailure.dns => l.oauthDnsError,
    ProviderOAuthTransportFailure.tls => l.oauthTlsError,
    ProviderOAuthTransportFailure.proxy => l.oauthProxyError,
    ProviderOAuthTransportFailure.connection => l.oauthConnectionError,
    ProviderOAuthTransportFailure.connectionTimeout => l.oauthConnectionTimeout,
    ProviderOAuthTransportFailure.sendTimeout => l.oauthSendTimeout,
    ProviderOAuthTransportFailure.receiveTimeout => l.oauthReceiveTimeout,
    ProviderOAuthTransportFailure.requestTimeout => l.oauthRequestTimeout,
    _ => null,
  };
  return transportSummary ??
      switch (error.kind) {
        ProviderOAuthFailure.loginRequired => l.oauthNeedsLogin,
        ProviderOAuthFailure.timeout => l.oauthTimeout,
        ProviderOAuthFailure.denied => l.oauthDenied,
        ProviderOAuthFailure.network => l.oauthNetworkError,
        ProviderOAuthFailure.quotaExceeded => l.oauthQuotaExceeded,
        ProviderOAuthFailure.usageUnavailable => l.oauthUsageUnavailable,
        ProviderOAuthFailure.requestRejected => switch (error.statusCode) {
          429 => l.oauthRateLimited,
          403 => l.oauthPermissionDenied,
          _ => l.oauthRequestFailed,
        },
        _ => l.oauthInvalidResponse,
      };
}
