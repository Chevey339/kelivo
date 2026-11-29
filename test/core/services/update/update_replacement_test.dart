import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final broken in [false, true]) {
    test(
      'AppImage replacement waits for exit and ${broken ? 'restores a package that fails to start' : 'starts the downloaded executable'}',
      () async {
        final dir = await Directory.systemTemp.createTemp('kelivo update ');
        addTearDown(() => dir.delete(recursive: true));
        final stage = await Directory('${dir.path}/staging').create();
        final target = File('${dir.path}/Kelivo Release.AppImage'),
            next = File('${stage.path}/new');
        final log = File('${dir.path}/launch.log'),
            failure = File('${dir.path}/failed');
        Future<void> executable(File file, String body) async {
          await file.writeAsString('#!/bin/sh\n$body\n');
          expect((await Process.run('chmod', ['+x', file.path])).exitCode, 0);
        }

        String report(String name) =>
            'echo $name > "${log.path}.tmp" && mv "${log.path}.tmp" "${log.path}"';
        await executable(target, report('old'));
        await executable(next, broken ? 'exit 1' : report('new'));
        final old = await Process.start('/bin/sh', ['-c', 'read stop']);
        final script = File('assets/update/replace.sh').absolute;
        final helper = await Process.start('/bin/sh', [
          script.path,
          '${old.pid}',
          target.path,
          stage.path,
          'linuxAppImage',
          failure.path,
        ], workingDirectory: dir.path);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect(await log.exists(), false);
        expect(await target.readAsString(), contains('echo old'));
        old.stdin.writeln();
        await old.stdin.close();
        await old.exitCode;
        expect(await helper.exitCode, broken ? 1 : 0);
        // The helper hands the executable to the OS. Under load it may exit
        // before the newly launched process gets scheduled to write its receipt.
        final deadline = Stopwatch()..start();
        while (!await log.exists() &&
            deadline.elapsed < const Duration(seconds: 10)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect((await log.readAsString()).trim(), broken ? 'old' : 'new');
        expect(await failure.exists(), broken);
        expect(await stage.exists(), false);
      },
      skip: Platform.isWindows,
    );
  }
}
