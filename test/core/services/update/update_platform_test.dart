import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/update/update_manifest.dart';
import 'package:Kelivo/core/services/update/update_downloader.dart';
import 'package:Kelivo/core/services/update/update_source.dart';

void main() {
  test('only the packaged Linux runner can claim the outer AppImage', () async {
    final root = await Directory.systemTemp.createTemp('kelivo-image-identity');
    addTearDown(() => root.delete(recursive: true));
    final mount = await Directory(
      '${root.path}/mount/usr/bin',
    ).create(recursive: true);
    final runner = await File('${mount.path}/kelivo').create();
    final external = await File('${root.path}/other-kelivo').create();
    final image = await File('${root.path}/My AppImage').create();
    final environment = {
      'APPDIR': mount.parent.parent.path,
      'APPIMAGE': image.path,
    };
    final packaged = await UpdatePlatform.detectLinux(
      environment,
      runner.path,
      Abi.linuxX64,
      noImpeller: true,
    );
    expect(packaged.target, UpdateTarget.linuxAppImage);
    expect(packaged.appImagePath, await image.resolveSymbolicLinks());
    expect(packaged.arch, 'x86_64');
    expect(packaged.noImpeller, true);
    final inherited = await UpdatePlatform.detectLinux(
      environment,
      external.path,
      Abi.linuxX64,
      noImpeller: false,
    );
    expect(inherited.target, UpdateTarget.releasePage);
    expect(inherited.appImagePath, isNull);
    await image.delete();
    expect(
      (await UpdatePlatform.detectLinux(
        environment,
        runner.path,
        Abi.linuxX64,
        noImpeller: false,
      )).target,
      UpdateTarget.releasePage,
    );
  });
  test(
    'upgrade cleanup preserves an AppImage launched from the download cache',
    () async {
      final root = await Directory.systemTemp.createTemp('kelivo-image-cache');
      addTearDown(() => root.delete(recursive: true));
      final downloader = UpdateDownloader(
        UpdateHttp(),
        cacheRoot: () async => root,
      );
      final running = await (await downloader.package(
        'Kelivo-1.3.7+89-x86_64.AppImage',
      )).create();
      final obsolete = await (await downloader.package(
        'Kelivo-1.3.6+88-x86_64.AppImage',
      )).create();
      await downloader.cleanObsolete(
        null,
        runningImage: await running.resolveSymbolicLinks(),
      );
      expect(await running.exists(), true);
      expect(await obsolete.exists(), false);
    },
  );
}
