import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/services/browser/browser_image.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _TempPaths extends PathProviderPlatform {
  _TempPaths(this.directory);
  final Directory directory;
  @override
  Future<String?> getTemporaryPath() async => directory.path;
}

void main() {
  final gif = base64Decode('R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==');
  final dataUrl = Uri.dataFromBytes(gif, mimeType: 'image/gif');

  test('only images and linked images expose an image source', () {
    const image = InAppWebViewHitTestResultType.IMAGE_TYPE;
    const linked = InAppWebViewHitTestResultType.SRC_IMAGE_ANCHOR_TYPE;
    Uri? hit(InAppWebViewHitTestResultType type, String value) =>
        browserImageSource(InAppWebViewHitTestResult(type: type, extra: value));
    final url = Uri.parse('https://example.org/image?size=2');
    expect(hit(image, url.toString()), url);
    expect(hit(linked, url.toString()), url);
    expect(hit(image, dataUrl.toString()), dataUrl);
    expect(
      hit(InAppWebViewHitTestResultType.SRC_ANCHOR_TYPE, url.toString()),
      isNull,
    );
    for (final value in [
      'data:text/plain,foo',
      'data:image/%FF,invalid',
      'file:///image.png',
      'blob:https://example.org/id',
      'kelivo://workspace/a.png',
      'https://ws-${'a' * 32}.kelivo.invalid/image',
    ]) {
      expect(hit(image, value), isNull);
    }
  });

  late Directory temporary;
  late PathProviderPlatform original;
  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('browser-image-test-');
    original = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TempPaths(temporary);
  });
  tearDown(() async {
    PathProviderPlatform.instance = original;
    await temporary.delete(recursive: true);
  });

  test(
    'embedded image uses original GIF bytes and cleans up after a failed action',
    () async {
      await expectLater(
        withBrowserImageFile(
          dataUrl,
          headersForUrl: (_) => fail('data images must not make a request'),
          use: (file, format) async {
            expect(format, 'gif');
            expect(file.path, endsWith('.gif'));
            expect(await file.readAsBytes(), gif);
            throw StateError('clipboard unavailable');
          },
        ),
        throwsStateError,
      );
      expect(await temporary.list().toList(), isEmpty);
    },
  );

  test(
    'redirects fetch headers for the destination and preserve the image bytes',
    () async {
      final origin = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final cdn = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => origin.close(force: true));
      addTearDown(() => cdn.close(force: true));
      final start = Uri.parse('http://127.0.0.1:${origin.port}/original');
      final end = Uri.parse('http://127.0.0.1:${cdn.port}/asset');
      final cookies = <String?>[];
      final referers = <String?>[];
      final page = start.resolve('/gallery?private').toString();
      origin.listen((request) async {
        cookies.add(request.headers.value('cookie'));
        referers.add(request.headers.value('referer'));
        if (request.uri.path == '/original') {
          await request.response.redirect(start.resolve('/redirect'));
        } else {
          await request.response.redirect(end);
        }
      });
      cdn.listen((request) async {
        cookies.add(request.headers.value('cookie'));
        referers.add(request.headers.value('referer'));
        request.response.add(gif);
        await request.response.close();
      });
      await withBrowserImageFile(
        start,
        referer: page,
        headersForUrl: (url) async => {
          'Cookie': Uri.parse(url).origin == start.origin ? 'page=1' : 'cdn=1',
        },
        use: (file, format) async {
          expect(format, 'gif');
          expect(await file.readAsBytes(), gif);
        },
      );
      expect(cookies, ['page=1', 'page=1', 'cdn=1']);
      expect(referers, [page, page, null]);
      expect(await temporary.list().toList(), isEmpty);
    },
  );

  test(
    'SVG with embedded artwork fails without publishing a partial image',
    () async {
      final source = Uri.dataFromString(
        '<svg xmlns="http://www.w3.org/2000/svg"><image href="data:image/gif;base64,${base64Encode(gif)}"/></svg>',
        mimeType: 'image/svg+xml',
      );
      await expectLater(
        withBrowserImageFile(
          source,
          headersForUrl: (_) => fail('inline image'),
          use: (_, _) => fail('partial image must not be saved'),
        ),
        throwsFormatException,
      );
      expect(await temporary.list().toList(), isEmpty);
    },
  );
}
