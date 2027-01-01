import 'package:dio/dio.dart' show CancelToken;
import 'package:http/http.dart' as http;

import '../../providers/settings_provider.dart';
import 'client_certificates.dart';
import 'dio_http_client.dart';

export 'dio_http_client.dart' show HttpLogMode;

/// HTTP client for requests to [config]'s endpoint, routed through the
/// provider's proxy and presenting its client certificate when configured.
http.Client providerHttpClient(
  ProviderConfig config, {
  CancelToken? cancelToken,
  Duration? timeout,
  HttpLogMode logMode = HttpLogMode.standard,
  void Function(http.BaseRequest)? onRequestDispatched,
}) {
  final certificateId = config.clientCertificateId;
  final securityContext = certificateId == null
      ? null
      : () => ClientCertificates.contextFor(certificateId);
  final host = (config.proxyHost ?? '').trim();
  final port = (config.proxyPort ?? '').trim();
  if (config.proxyEnabled == true && host.isNotEmpty && port.isNotEmpty) {
    final user = (config.proxyUsername ?? '').trim();
    final pass = (config.proxyPassword ?? '').trim();
    return DioHttpClient(
      proxy: NetworkProxyConfig(
        enabled: true,
        type: ProviderConfig.resolveProxyType(config.proxyType),
        host: host,
        port: int.tryParse(port) ?? 8080,
        username: user.isEmpty ? null : user,
        password: pass.isEmpty ? null : pass,
      ),
      cancelToken: cancelToken,
      timeout: timeout,
      logMode: logMode,
      onRequestDispatched: onRequestDispatched,
      securityContext: securityContext,
    );
  }
  return DioHttpClient(
    cancelToken: cancelToken,
    timeout: timeout,
    logMode: logMode,
    onRequestDispatched: onRequestDispatched,
    securityContext: securityContext,
  );
}
