import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/shared/widgets/avatar_image.dart';
import 'package:Kelivo/utils/avatar_cache.dart';
import 'package:Kelivo/utils/safe_resize_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image;
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  int calls = 0;
  @override
  Future<String?> getApplicationDocumentsPath() async {
    calls++;
    return path;
  }

  @override
  Future<String?> getApplicationSupportPath() async {
    calls++;
    return path;
  }
}

Future<void> _waitForAvatarWidth(WidgetTester tester, int width) async {
  final elapsed = Stopwatch()..start();
  do {
    // File I/O and image decoding complete outside the widget test clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    if (tester
        .widgetList<RawImage>(find.byType(RawImage))
        .any((image) => image.image?.width == width)) {
      return;
    }
  } while (elapsed.elapsed < const Duration(seconds: 5));
  fail('Avatar did not finish loading an image of width $width');
}

void main() {
  testWidgets(
    'keeps the decoded file avatar visible as an Android back gesture finishes',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('avatar_back_');
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File.fromUri(directory.uri.resolve('avatar.png'))
        ..writeAsBytesSync(image.encodePng(image.Image(width: 2, height: 2)));
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: Center(
            child: AvatarImage(
              source: file.path,
              size: 40,
              fallback: const SizedBox(),
            ),
          ),
        ),
      );
      await _waitForAvatarWidth(tester, 2);
      final raw = find.byType(RawImage, skipOffstage: false);
      final decoded = tester.widget<RawImage>(raw).image!;
      navigator.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()),
      );
      await tester.pumpAndSettle();

      Future<void> send(MethodCall call) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            SystemChannels.backGesture.name,
            SystemChannels.backGesture.codec.encodeMethodCall(call),
            (_) {},
          );
      for (final (method, progress) in const [
        ('startBackGesture', 0.0),
        ('updateBackGestureProgress', 0.35),
      ]) {
        await send(
          MethodCall(method, {
            'touchOffset': [700.0, 300.0],
            'progress': progress,
            'swipeEdge': 1,
          }),
        );
        await tester.pump();
      }
      expect(navigator.currentState!.userGestureInProgress, isTrue);
      await send(const MethodCall('commitBackGesture'));
      do {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.widget<RawImage>(raw).image?.isCloneOf(decoded), isTrue);
      } while (tester.binding.hasScheduledFrame);
      expect(navigator.currentState!.canPop(), isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'rebuilds reuse a lookup; source changes and eviction reload the image',
    (tester) async {
      final originalPaths = PathProviderPlatform.instance;
      final root = await tester.runAsync(
        () => Directory.systemTemp.createTemp('avatar_widget_'),
      );
      final paths = _Paths(root!.path);
      PathProviderPlatform.instance = paths;
      AvatarCache.clearMemory();
      addTearDown(() async {
        PathProviderPlatform.instance = originalPaths;
        AvatarCache.clearMemory();
        await root.delete(recursive: true);
      });
      var size = 2;
      var requests = 0;
      Uint8List bytes() => Uint8List.fromList(
        image.encodePng(image.Image(width: size, height: size)),
      );
      Widget host(String url) => MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 3),
          child: Center(
            child: AvatarImage(
              source: url,
              isNetwork: true,
              size: 32,
              fallback: const Text('placeholder'),
            ),
          ),
        ),
      );
      await http.runWithClient(
        () async {
          const first = 'https://avatar.test/first.png';
          await tester.pumpWidget(host(first));
          await _waitForAvatarWidth(tester, 2);
          expect(requests, 1);
          final provider =
              tester.widget<Image>(find.byType(Image)).image as SafeResizeImage;
          expect(
            (provider.width, provider.height, provider.fit),
            (96, 96, SafeResizeFit.cover),
          );
          final calls = paths.calls;
          for (var i = 0; i < 5; i++) {
            await tester.pumpWidget(host(first));
          }
          expect(paths.calls, calls);
          expect(requests, 1);

          const second = 'https://avatar.test/second.png';
          size = 3;
          await tester.pumpWidget(host(second));
          await _waitForAvatarWidth(tester, size);
          expect(requests, 2);

          size = 4;
          await tester.runAsync(() => AvatarCache.evict(second));
          await _waitForAvatarWidth(tester, size);
          expect(requests, 3);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
        () => MockClient((_) async {
          requests++;
          return http.Response.bytes(bytes(), 200);
        }),
      );
    },
  );
  for (final unmounted in [false, true]) {
    testWidgets(
      'cache eviction refreshes ${unmounted ? "unmounted" : "other-size"} decoded images',
      (tester) async {
        final originalPaths = PathProviderPlatform.instance;
        final root = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('avatar_revision_'),
        ))!;
        PathProviderPlatform.instance = _Paths(root.path);
        AvatarCache.clearMemory();
        addTearDown(() async {
          PathProviderPlatform.instance = originalPaths;
          AvatarCache.clearMemory();
          await root.delete(recursive: true);
        });
        var pixels = 2;
        var requests = 0;
        var displaySize = 82.0;
        const url = 'https://avatar.test/versioned.png';
        Widget host() => MaterialApp(
          home: Center(
            child: AvatarImage(
              source: url,
              isNetwork: true,
              size: displaySize,
              fallback: const Text('loading'),
            ),
          ),
        );
        await http.runWithClient(
          () async {
            await tester.pumpWidget(host());
            await _waitForAvatarWidth(tester, 2);
            if (unmounted) {
              await tester.pumpWidget(const SizedBox.shrink());
            } else {
              displaySize = 32;
              await tester.pumpWidget(host());
              await _waitForAvatarWidth(tester, 2);
            }
            pixels = 4;
            await tester.runAsync(() => AvatarCache.evict(url));
            if (!unmounted) await _waitForAvatarWidth(tester, 4);
            displaySize = 82;
            await tester.pumpWidget(host());
            await _waitForAvatarWidth(tester, 4);
            expect(requests, 2);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          },
          () => MockClient((_) async {
            requests++;
            return http.Response.bytes(
              image.encodePng(image.Image(width: pixels, height: pixels)),
              200,
            );
          }),
        );
      },
    );
  }
}
