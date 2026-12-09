import 'dart:io';

import 'package:dio/dio.dart';

bool isBrowserDownloadUrl(Uri uri) =>
    (uri.isScheme('http') || uri.isScheme('https')) &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty;

/// Each hop gets only the cookies for that destination, including redirects.
Future<void> downloadBrowserFile(
  Uri source,
  String path, {
  required Future<Map<String, String>> Function(String)? headersForUrl,
  required CancelToken cancelToken,
  ProgressCallback? onProgress,
  String? referer,
}) async {
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(minutes: 2),
    ),
  );
  try {
    var current = source;
    for (var redirects = 0; ; redirects++) {
      if (!isBrowserDownloadUrl(current)) {
        throw const FormatException('Only HTTP downloads are supported');
      }
      final response = await client.download(
        current.toString(),
        path,
        cancelToken: cancelToken,
        options: Options(
          headers: {
            ...?await headersForUrl?.call(current.toString()),
            if (referer != null) HttpHeaders.refererHeader: referer,
          },
          followRedirects: false,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 400,
        ),
        onReceiveProgress: onProgress,
      );
      if (response.statusCode! < 300) return;
      final location = response.headers.value('location');
      if (location == null || redirects >= 5) {
        throw const HttpException('Invalid download redirect');
      }
      final next = current.resolve(location);
      if (current.isScheme('https') && !next.isScheme('https')) {
        throw const HttpException('Unsafe download redirect');
      }
      // Only the initial image request was observed. A same-origin hop
      // inherits its policy unless the redirect response changes it.
      if (!isBrowserDownloadUrl(next) ||
          current.origin != next.origin ||
          response.headers.map.containsKey('referrer-policy')) {
        referer = null;
      }
      current = next;
    }
  } finally {
    client.close(force: true);
  }
}
