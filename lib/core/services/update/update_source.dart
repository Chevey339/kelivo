import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'update_manifest.dart';

/// Follow release-CDN redirects explicitly so every hop stays on HTTPS.
class UpdateHttp {
  UpdateHttp([Dio? dio])
    : dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );
  final Dio dio;

  Future<Response<ResponseBody>> request(
    Uri url, {
    String method = 'GET',
    Map<String, String>? headers,
    CancelToken? cancel,
  }) async {
    for (var hops = 0; hops < 8; hops++) {
      if (url.scheme != 'https') {
        throw const FormatException('Update URL must use HTTPS');
      }
      final res = await dio.requestUri<ResponseBody>(
        url,
        options: Options(
          method: method,
          headers: {'accept-encoding': 'identity', ...?headers},
          followRedirects: false,
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
        ),
        cancelToken: cancel,
      );
      if (!const {301, 302, 303, 307, 308}.contains(res.statusCode)) return res;
      final location = res.headers.value('location');
      await discard(res);
      if (location == null) {
        throw const FormatException('Missing redirect location');
      }
      url = url.resolve(location);
    }
    throw const FormatException('Too many update redirects');
  }

  static Future<void> discard(Response<ResponseBody> response) async {
    await response.data?.stream.listen(null).cancel();
  }

  static bool missing(Response<ResponseBody> response) =>
      response.statusCode == 404 ||
      (response.statusCode == 200 &&
          (response.headers.value('content-type') ?? '')
              .toLowerCase()
              .startsWith('text/html'));
}

class UpdatePackageUnavailable implements Exception {
  const UpdatePackageUnavailable();
}

class UpdateSource {
  UpdateSource(this.http);
  final UpdateHttp http;

  Future<Map<String, dynamic>> _json(Uri uri) async {
    final response = await http.request(uri);
    if (response.statusCode != 200) {
      await UpdateHttp.discard(response);
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    final text = await utf8.decoder.bind(response.data!.stream).join();
    return jsonDecode(text) as Map<String, dynamic>;
  }

  Future<({UpdateManifest? available, UpdateManifest? current})> check(
    UpdatePlatform platform,
    String currentVersion, {
    String? country,
  }) async {
    const local = String.fromEnvironment('KELIVO_UPDATE_MANIFEST_FILE');
    final json = kDebugMode && local.isNotEmpty
        ? jsonDecode(await File(local).readAsString()) as Map<String, dynamic>
        : await _json(
            Uri.https('kelivo.psycheas.top', '/release.json', {
              'kelivo': DateTime.now().millisecondsSinceEpoch.toString(),
            }),
          );
    final manifest = UpdateManifest.fromJson(json);
    const unavailable = (available: null, current: null);
    final comparison = UpdateManifest.compareVersions(
      manifest.version,
      currentVersion,
    );
    if (comparison < 0) return unavailable;
    if (comparison == 0) {
      return (available: null, current: manifest);
    }
    if (platform.target == UpdateTarget.appStore) {
      final lookup = await _json(
        Uri.https('itunes.apple.com', '/lookup', {
          'id': '6752122930',
          if (country != null && country.length == 2) 'country': country,
        }),
      );
      final results = lookup['results'] as List;
      if (results.isEmpty) return unavailable;
      // Only announce an approved release once its corresponding store listing is live.
      if (UpdateManifest.compareVersions(
            results.first['version'] as String,
            manifest.version,
          ) !=
          0) {
        return unavailable;
      }
    }
    return (available: manifest, current: null);
  }

  Future<int> packageSize(List<Uri> urls) async {
    for (final url in urls) {
      final res = await http.request(url, method: 'HEAD');
      await UpdateHttp.discard(res);
      if (UpdateHttp.missing(res)) continue;
      final size = int.tryParse(res.headers.value('content-length') ?? '');
      if (res.statusCode != 200 || size == null || size <= 0) {
        throw HttpException('Invalid package metadata', uri: url);
      }
      return size;
    }
    throw const UpdatePackageUnavailable();
  }
}
