import 'dart:io';

import 'package:Kelivo/shared/utils/share.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

class _WindowsFile extends Fake implements File {
  _WindowsFile(this.path);

  @override
  final String path;

  @override
  Future<String> resolveSymbolicLinks() async {
    expect(path, r'D:images\pic.png');
    return r'D:\Photos\images\pic.png';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final requests = <Map>[];

  setUp(() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'share');
      requests.add(call.arguments as Map);
      return ShareResult.unavailable.raw;
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
    requests.clear();
  });

  test('Windows resolves relative paths and preserves UNC roots', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await IOOverrides.runZoned(() async {
      await shareHostFile('./assets/app_icon.png');
      await shareHostFile(r'\images/pic.png');
      await shareHostFile('//server/share/dir/file.jpg');
    }, getCurrentDirectory: () => Directory(r'D:\My App'));

    expect(requests.map((request) => request['paths']), [
      [r'D:\My App\assets\app_icon.png'],
      [r'D:\images\pic.png'],
      [r'\\server\share\dir\file.jpg'],
    ]);
    expect(requests.map((request) => request['title']), [
      'app_icon.png',
      'pic.png',
      'file.jpg',
    ]);
  });

  test('Windows resolves a drive-relative file on its own drive', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await IOOverrides.runZoned(
      () => shareHostFile('D:images/pic.png'),
      getCurrentDirectory: () => Directory(r'C:\My App'),
      createFile: _WindowsFile.new,
    );
    expect(requests.single['paths'], [r'D:\Photos\images\pic.png']);
    expect(requests.single['title'], 'pic.png');
  });

  test(
    'Windows replaces the previous payload when switching share types',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await sharePlainText('provider config', subject: 'Providers');
      final result = await shareHostFile(r'\\server\Shared Work/文件/报告 1.pdf');
      await sharePlainText('https://example.com/image');

      expect(result.status, ShareResultStatus.unavailable);
      expect(requests, hasLength(3));
      expect(requests[0]['title'], 'Providers');
      expect(requests[0]['text'], 'provider config');
      expect(requests[1]['text'], '');
      expect(requests[1]['title'], '报告 1.pdf');
      expect(requests[1]['paths'], [r'\\server\Shared Work\文件\报告 1.pdf']);
      expect(requests[1]['mimeTypes'], ['application/pdf']);
      expect(requests[2]['title'], 'Kelivo');
      expect(requests[2]['text'], 'https://example.com/image');
      expect(requests[2]['paths'], isEmpty);
      expect(requests[2]['mimeTypes'], isEmpty);
    },
  );

  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.iOS,
    TargetPlatform.android,
  ]) {
    test(
      '$platform preserves paths, MIME types, subjects and popover origins',
      () async {
        debugDefaultTargetPlatformOverride = platform;
        const path = r'/tmp/报告\1';
        const origin = Rect.fromLTWH(10, 20, 30, 40);
        await shareHostFile(
          path,
          mimeType: 'image/png',
          subject: 'Export',
          sharePositionOrigin: origin,
        );
        await sharePlainText('hello', subject: 'Greeting');

        expect(requests.first, {
          'paths': [path],
          'mimeTypes': ['image/png'],
          'subject': 'Export',
          'originX': 10.0,
          'originY': 20.0,
          'originWidth': 30.0,
          'originHeight': 40.0,
        });
        expect(requests.last, {'text': 'hello', 'subject': 'Greeting'});
      },
    );
  }
}
