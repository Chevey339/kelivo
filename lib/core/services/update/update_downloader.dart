import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'update_source.dart';

class UpdateDownloader {
  UpdateDownloader(this.http, {this.cacheRoot = getApplicationCacheDirectory});
  final UpdateHttp http;
  final Future<Directory> Function() cacheRoot;

  Future<Directory> directory() async => Directory(
    p.join((await cacheRoot()).path, 'app-updates'),
  ).create(recursive: true);
  Future<File> package(String filename) async =>
      File(p.join((await directory()).path, filename));

  Future<int> partialLength(File file) async {
    try {
      final part = File('${file.path}.part');
      return await part.exists() ? await part.length() : 0;
    } on FileSystemException catch (e) {
      debugPrint('Update partial file: $e');
      return 0;
    }
  }

  Future<void> discardPartial(File file) =>
      _delete(File('${file.path}.part'), mustRemove: true);

  Future<void> removePackage(File file, {bool mustRemove = false}) async {
    for (final suffix in ['', '.part', '.failed']) {
      await _delete(File('${file.path}$suffix'), mustRemove: mustRemove);
    }
  }

  // Windows can relaunch Kelivo before Setup releases its executable. Retry
  // any leftover packages on the next launch without delaying the updated UI.
  Future<void> cleanObsolete(String? keepPath, {String? runningImage}) async {
    try {
      final dir = Directory(p.join((await cacheRoot()).path, 'app-updates'));
      if (!await dir.exists()) return;
      await for (final entry in dir.list(followLinks: false)) {
        if (entry is! File) continue;
        final name = p.basename(entry.path);
        if (!(name.startsWith('Kelivo_') || name.startsWith('Kelivo-'))) {
          continue;
        }
        if (keepPath != null &&
            (entry.path == keepPath ||
                entry.path == '$keepPath.part' ||
                entry.path == '$keepPath.failed')) {
          continue;
        }
        if (runningImage != null &&
            await FileSystemEntity.identical(entry.path, runningImage)) {
          continue;
        }
        await _delete(entry);
      }
    } on FileSystemException catch (e) {
      debugPrint('Update cache cleanup: $e');
    }
  }

  Future<void> _delete(File file, {bool mustRemove = false}) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (e) {
      if (mustRemove) rethrow;
      debugPrint('Update cache cleanup: $e');
    }
  }

  Future<File> download({
    required List<Uri> urls,
    required File file,
    required int total,
    required CancelToken cancel,
    required void Function(int) onProgress,
  }) async {
    if (await file.exists() && await file.length() == total) return file;
    final part = File('${file.path}.part');
    var start = await part.exists() ? await part.length() : 0;
    if (start >= total) {
      await part.delete();
      start = 0;
    }
    for (final url in urls) {
      Future<Response<ResponseBody>> get() => http.request(
        url,
        headers: {if (start > 0) 'range': 'bytes=$start-'},
        cancel: cancel,
      );
      var response = await get();
      if (response.statusCode == 416 && start > 0) {
        await UpdateHttp.discard(response);
        start = 0;
        response = await get();
      }
      if (UpdateHttp.missing(response)) {
        await UpdateHttp.discard(response);
        continue;
      }
      if (response.statusCode == 200) {
        start =
            0; // Some CDNs ignore Range. Replace the partial, never append a full body.
      } else if (response.statusCode != 206 ||
          response.headers.value('content-range') !=
              'bytes $start-${total - 1}/$total') {
        await UpdateHttp.discard(response);
        throw HttpException(
          'Invalid update response ${response.statusCode}',
          uri: url,
        );
      }
      final length = response.headers.value('content-length');
      if (length != null && int.tryParse(length) != total - start) {
        await UpdateHttp.discard(response);
        throw const FormatException('Package length changed');
      }
      final output = await part.open(
        mode: start == 0 ? FileMode.write : FileMode.append,
      );
      var received = start;
      final watch = Stopwatch()..start();
      onProgress(received);
      try {
        await for (final bytes in response.data!.stream) {
          if (cancel.isCancelled) throw cancel.cancelError!;
          if (received + bytes.length > total) {
            throw const FormatException('Package larger than advertised');
          }
          await output.writeFrom(bytes);
          received += bytes.length;
          if (watch.elapsedMilliseconds >= 250) {
            onProgress(received);
            watch.reset();
          }
        }
        if (cancel.isCancelled) throw cancel.cancelError!;
        if (received != total) {
          throw const FormatException('Incomplete package');
        }
        await output.flush();
      } finally {
        await output.close();
      }
      final ready = await part.rename(file.path);
      onProgress(received);
      return ready;
    }
    throw const HttpException('Release package is unavailable');
  }
}
