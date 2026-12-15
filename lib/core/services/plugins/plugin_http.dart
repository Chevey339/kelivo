import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

typedef PluginHttpAddressResolver =
    Future<List<InternetAddress>> Function(String host);
typedef PluginHttpAdapterFactory = HttpClientAdapter Function();

class PluginHttpException implements Exception {
  const PluginHttpException(this.message);

  final String message;

  @override
  String toString() => 'PluginHttpException: $message';
}

class PluginHttpResponse {
  PluginHttpResponse({
    required this.status,
    required Map<String, String> headers,
    required this.body,
    required this.finalUri,
  }) : headers = Map.unmodifiable(headers);

  final int status;
  final Map<String, String> headers;
  final String body;
  final Uri finalUri;
}

class PluginHttpMediator {
  PluginHttpMediator({
    Duration timeout = const Duration(seconds: 20),
    int maxRequestBodyBytes = 256 * 1024,
    int maxResponseBodyBytes = 1024 * 1024,
    int maxHeaderCount = 32,
    PluginHttpAddressResolver? resolver,
    this.adapterFactory,
  }) : assert(timeout > Duration.zero),
       assert(maxRequestBodyBytes >= 0),
       assert(maxResponseBodyBytes >= 0),
       assert(maxHeaderCount > 0),
       _timeout = timeout,
       _maxRequestBodyBytes = maxRequestBodyBytes,
       _maxResponseBodyBytes = maxResponseBodyBytes,
       _maxHeaderCount = maxHeaderCount,
       _resolver = resolver ?? InternetAddress.lookup;

  static const int maxRedirects = 3;
  static const int maxPermissions = 64;
  static const int maxPermissionLength = 2048;
  static const int maxHeaderNameBytes = 64;
  static const int maxHeaderValueBytes = 8 * 1024;
  static const int maxResponseHeaderCount = 128;

  static const _allowedMethods = {
    'GET',
    'HEAD',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'OPTIONS',
  };
  static const _allowedHeaders = {
    'accept',
    'accept-language',
    'cache-control',
    'content-type',
    'if-match',
    'if-modified-since',
    'if-none-match',
    'if-unmodified-since',
    'range',
    'user-agent',
  };
  static final RegExp _headerName = RegExp(r"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$");
  static final RegExp _ambiguousPath = RegExp(
    r'%2f|%5c|%00',
    caseSensitive: false,
  );

  final Duration _timeout;
  final int _maxRequestBodyBytes;
  final int _maxResponseBodyBytes;
  final int _maxHeaderCount;
  final PluginHttpAddressResolver _resolver;
  final PluginHttpAdapterFactory? adapterFactory;

  Future<PluginHttpResponse> fetch({
    required String pluginId,
    required List<String> permissions,
    required String method,
    required Uri uri,
    Map<String, String> headers = const {},
    String? body,
  }) async {
    if (pluginId.isEmpty || pluginId.length > 128) {
      throw const PluginHttpException('Invalid plugin id');
    }
    final upperMethod = method.toUpperCase();
    if (!_allowedMethods.contains(upperMethod)) {
      throw PluginHttpException('HTTP method is not allowed: $method');
    }
    final grants = _parsePermissions(permissions);
    final requestHeaders = _validateHeaders(headers);
    final bodyBytes = body == null ? null : utf8.encode(body);
    if (bodyBytes != null && bodyBytes.length > _maxRequestBodyBytes) {
      throw const PluginHttpException('Request body exceeds the size limit');
    }

    final pinnedAddresses = <String, List<InternetAddress>>{};
    final adapter = _createAdapter(pinnedAddresses);
    final cancelToken = CancelToken();
    final timer = Timer(
      _timeout,
      () => cancelToken.cancel('Request timed out'),
    );
    try {
      return await _performRequest(
        adapter: adapter,
        cancelToken: cancelToken,
        grants: grants,
        pinnedAddresses: pinnedAddresses,
        method: upperMethod,
        uri: uri,
        headers: requestHeaders,
        body: bodyBytes,
      ).timeout(_timeout);
    } on TimeoutException {
      cancelToken.cancel('Request timed out');
      throw const PluginHttpException('Request timed out');
    } on DioException catch (error) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          cancelToken.isCancelled) {
        throw const PluginHttpException('Request timed out');
      }
      throw const PluginHttpException('HTTP transport failed');
    } on SocketException {
      throw const PluginHttpException('HTTP transport failed');
    } on FormatException {
      throw const PluginHttpException('Invalid HTTP response or redirect');
    } finally {
      timer.cancel();
      adapter.close(force: true);
    }
  }

  List<_Permission> _parsePermissions(List<String> permissions) {
    if (permissions.isEmpty || permissions.length > maxPermissions) {
      throw const PluginHttpException('Network permission was not granted');
    }
    return permissions.map(_Permission.parse).toList(growable: false);
  }

  Map<String, String> _validateHeaders(Map<String, String> headers) {
    if (headers.length > _maxHeaderCount) {
      throw const PluginHttpException('Too many request headers');
    }
    final result = <String, String>{};
    for (final entry in headers.entries) {
      final name = entry.key.toLowerCase();
      if (name.length > maxHeaderNameBytes ||
          !_headerName.hasMatch(name) ||
          !_allowedHeaders.contains(name)) {
        throw PluginHttpException(
          'Request header is not allowed: ${entry.key}',
        );
      }
      if (utf8.encode(entry.value).length > maxHeaderValueBytes ||
          entry.value.contains('\r') ||
          entry.value.contains('\n')) {
        throw PluginHttpException('Invalid request header value: ${entry.key}');
      }
      result[name] = entry.value;
    }
    return result;
  }

  HttpClientAdapter _createAdapter(
    Map<String, List<InternetAddress>> pinnedAddresses,
  ) {
    final customFactory = adapterFactory;
    if (customFactory != null) return customFactory();
    return IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient()
          ..connectionTimeout = _timeout
          ..idleTimeout = _timeout;
        client.connectionFactory = (uri, proxyHost, proxyPort) async {
          final addresses = pinnedAddresses[uri.host.toLowerCase()];
          if (addresses == null || addresses.isEmpty) {
            throw const PluginHttpException(
              'No validated address for HTTP connection',
            );
          }
          Future<Socket> connect() async {
            final socket = await Socket.connect(
              addresses.first,
              uri.port,
              timeout: _timeout,
            );
            try {
              return await SecureSocket.secure(socket, host: uri.host);
            } catch (_) {
              socket.destroy();
              rethrow;
            }
          }

          final connection = connect();
          return ConnectionTask.fromSocket(
            connection,
            () async => (await connection).destroy(),
          );
        };
        return client;
      },
    );
  }

  Future<PluginHttpResponse> _performRequest({
    required HttpClientAdapter adapter,
    required CancelToken cancelToken,
    required List<_Permission> grants,
    required Map<String, List<InternetAddress>> pinnedAddresses,
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Uint8List? body,
  }) async {
    final dio = Dio(
      BaseOptions(
        connectTimeout: _timeout,
        sendTimeout: _timeout,
        receiveTimeout: _timeout,
        followRedirects: false,
        validateStatus: (_) => true,
        responseType: ResponseType.stream,
        persistentConnection: false,
      ),
    )..httpClientAdapter = adapter;

    var currentMethod = method;
    var currentUri = uri;
    var currentHeaders = Map<String, String>.of(headers);
    var currentBody = body;

    for (var redirectCount = 0; ; redirectCount++) {
      await _validateTarget(currentUri, grants, pinnedAddresses);
      final response = await dio.request<ResponseBody>(
        currentUri.toString(),
        data: currentBody,
        cancelToken: cancelToken,
        options: Options(
          method: currentMethod,
          headers: currentHeaders,
          responseType: ResponseType.stream,
          followRedirects: false,
          validateStatus: (_) => true,
        ),
      );
      final responseBody = response.data;
      if (responseBody == null) {
        throw const PluginHttpException('Missing HTTP response body stream');
      }

      final location = _redirectLocation(response);
      if (location != null) {
        await _cancelBody(responseBody);
        if (redirectCount >= maxRedirects) {
          throw const PluginHttpException('Too many HTTP redirects');
        }
        final redirectUri = currentUri.resolve(location);
        if (redirectUri.hasFragment) {
          currentUri = redirectUri.replace(fragment: '');
        } else {
          currentUri = redirectUri;
        }
        final status = response.statusCode;
        if (status == 303 ||
            ((status == 301 || status == 302) && currentMethod == 'POST')) {
          if (currentMethod != 'HEAD') currentMethod = 'GET';
          currentBody = null;
          currentHeaders = Map<String, String>.of(currentHeaders)
            ..remove('content-type');
        }
        continue;
      }

      final bytes = await _readResponseBody(responseBody);
      return PluginHttpResponse(
        status: response.statusCode ?? 0,
        headers: _responseHeaders(response.headers),
        body: utf8.decode(bytes),
        finalUri: currentUri,
      );
    }
  }

  Future<void> _validateTarget(
    Uri uri,
    List<_Permission> grants,
    Map<String, List<InternetAddress>> pinnedAddresses,
  ) async {
    if (uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        _ambiguousPath.hasMatch(uri.path) ||
        uri.path.contains('\\')) {
      throw const PluginHttpException('URL must be an unambiguous HTTPS URL');
    }
    final normalizedUri = uri.normalizePath();
    if (!grants.any((grant) => grant.matches(normalizedUri))) {
      throw const PluginHttpException('Network permission was not granted');
    }

    final literal = InternetAddress.tryParse(uri.host);
    final addresses = literal != null ? [literal] : await _resolver(uri.host);
    if (addresses.isEmpty ||
        addresses.any((address) => !isPublicPluginAddress(address))) {
      throw const PluginHttpException('Destination address is not public');
    }
    pinnedAddresses[uri.host.toLowerCase()] = List.unmodifiable(addresses);
  }

  String? _redirectLocation(Response<ResponseBody> response) {
    const redirectStatuses = {301, 302, 303, 307, 308};
    if (!redirectStatuses.contains(response.statusCode)) return null;
    final values = response.headers.map['location'];
    if (values == null || values.isEmpty || values.first.isEmpty) {
      throw const PluginHttpException('Redirect is missing a location');
    }
    return values.first;
  }

  Future<void> _cancelBody(ResponseBody body) async {
    final subscription = body.stream.listen((_) {});
    await subscription.cancel();
  }

  Future<Uint8List> _readResponseBody(ResponseBody body) async {
    final declaredLength = body.headers['content-length']?.firstOrNull;
    if (declaredLength != null) {
      final length = int.tryParse(declaredLength);
      if (length != null && length > _maxResponseBodyBytes) {
        await _cancelBody(body);
        throw const PluginHttpException('Response body exceeds the size limit');
      }
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in body.stream) {
      if (builder.length + chunk.length > _maxResponseBodyBytes) {
        throw const PluginHttpException('Response body exceeds the size limit');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  Map<String, String> _responseHeaders(Headers headers) {
    if (headers.map.length > maxResponseHeaderCount) {
      throw const PluginHttpException('Too many response headers');
    }
    final result = <String, String>{};
    for (final entry in headers.map.entries) {
      if (entry.key == 'set-cookie' || entry.key == 'set-cookie2') continue;
      final value = entry.value.join(', ');
      if (utf8.encode(value).length > maxHeaderValueBytes) {
        throw const PluginHttpException(
          'Response header exceeds the size limit',
        );
      }
      result[entry.key] = value;
    }
    return result;
  }
}

class _Permission {
  const _Permission({
    required this.host,
    required this.port,
    required this.path,
    required this.prefix,
  });

  factory _Permission.parse(String value) {
    if (value.isEmpty ||
        value.length > PluginHttpMediator.maxPermissionLength) {
      throw const PluginHttpException('Invalid network permission');
    }
    final wildcard = value.endsWith('*');
    if ('*'.allMatches(value).length > 1 ||
        (wildcard && !value.endsWith('/*') && value != '*')) {
      throw const PluginHttpException('Invalid network permission path');
    }
    final uri = Uri.parse(value);
    if (uri.scheme != 'https' ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        PluginHttpMediator._ambiguousPath.hasMatch(uri.path) ||
        uri.path.contains('\\')) {
      throw const PluginHttpException('Invalid network permission');
    }
    var path = uri.normalizePath().path;
    if (wildcard) path = path.substring(0, path.length - 1);
    return _Permission(
      host: uri.host.toLowerCase(),
      port: uri.port,
      path: path.isEmpty ? '/' : path,
      prefix: wildcard || uri.path.isEmpty,
    );
  }

  final String host;
  final int port;
  final String path;
  final bool prefix;

  bool matches(Uri uri) {
    if (uri.host.toLowerCase() != host || uri.port != port) return false;
    final targetPath = uri.path.isEmpty ? '/' : uri.path;
    if (!prefix) return targetPath == path;
    if (path == '/') return true;
    return targetPath.startsWith(path);
  }
}

bool isPublicPluginAddress(InternetAddress address) {
  final bytes = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) {
    return _isPublicIPv4(bytes);
  }
  if (address.type != InternetAddressType.IPv6 || bytes.length != 16) {
    return false;
  }

  final mapped =
      bytes.take(10).every((byte) => byte == 0) &&
      bytes[10] == 0xff &&
      bytes[11] == 0xff;
  if (mapped) return _isPublicIPv4(bytes.sublist(12));
  // IPv4-compatible IPv6 addresses are deprecated and must not bypass IPv4
  // special-use filtering through a different address family.
  if (bytes.take(12).every((byte) => byte == 0)) return false;
  if (bytes.every((byte) => byte == 0)) return false;
  if (bytes.take(15).every((byte) => byte == 0) && bytes[15] == 1) {
    return false;
  }
  if (bytes[0] & 0xfe == 0xfc ||
      bytes[0] == 0xfe && bytes[1] & 0xc0 == 0x80 ||
      bytes[0] == 0xfe && bytes[1] & 0xc0 == 0xc0 ||
      bytes[0] == 0xff ||
      bytes[0] == 0x01 &&
          bytes[1] == 0x00 &&
          bytes[2] == 0x00 &&
          bytes[3] == 0x00 ||
      bytes[0] == 0x20 &&
          bytes[1] == 0x01 &&
          bytes[2] == 0x00 &&
          (bytes[3] == 0x00 || bytes[3] == 0x02) ||
      bytes[0] == 0x20 &&
          bytes[1] == 0x01 &&
          bytes[2] == 0x0d &&
          bytes[3] == 0xb8 ||
      bytes[0] == 0x00 &&
          bytes[1] == 0x64 &&
          bytes[2] == 0xff &&
          bytes[3] == 0x9b) {
    return false;
  }
  return true;
}

bool _isPublicIPv4(List<int> bytes) {
  if (bytes.length != 4) return false;
  final a = bytes[0];
  final b = bytes[1];
  final c = bytes[2];
  if (a == 0 ||
      a == 10 ||
      a == 127 ||
      a >= 224 ||
      a == 100 && b >= 64 && b <= 127 ||
      a == 169 && b == 254 ||
      a == 172 && b >= 16 && b <= 31 ||
      a == 192 && b == 0 && c == 0 ||
      a == 192 && b == 0 && c == 2 ||
      a == 192 && b == 88 && c == 99 ||
      a == 192 && b == 168 ||
      a == 198 && (b == 18 || b == 19) ||
      a == 198 && b == 51 && c == 100 ||
      a == 203 && b == 0 && c == 113) {
    return false;
  }
  return true;
}
