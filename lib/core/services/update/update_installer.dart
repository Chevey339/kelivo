import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

import 'update_manifest.dart';

class InvalidUpdatePackage implements Exception {
  const InvalidUpdatePackage(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

/// hdiutil also rejects valid images when DiskImages is busy or unavailable.
class UpdateImageUnavailable implements Exception {
  const UpdateImageUnavailable(this.cause);
  final ProcessException cause;
  @override
  String toString() => cause.toString();
}

class UpdateInstaller {
  String? _targetPath(UpdatePlatform platform) {
    if (platform.target == UpdateTarget.linuxAppImage) {
      return platform.appImagePath;
    }
    final exe = Platform.resolvedExecutable;
    if (platform.target != UpdateTarget.macos) return exe;
    final bundle = p.dirname(p.dirname(p.dirname(exe)));
    final home = Platform.environment['HOME'];
    if (!bundle.endsWith('.app') ||
        !(p.isWithin('/Applications', bundle) ||
            home != null && p.isWithin(p.join(home, 'Applications'), bundle))) {
      return null;
    }
    return bundle;
  }

  Future<bool> canInstall(UpdatePlatform platform) async {
    final target = platform.target;
    if (target.isLinuxManualPackage) return false;
    if (target == UpdateTarget.android || target == UpdateTarget.windowsSetup) {
      return true;
    }
    final path = _targetPath(platform);
    if (path == null || !p.isAbsolute(path)) return false;
    try {
      final probe = await Directory(
        p.dirname(path),
      ).createTemp('.kelivo-check-');
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<bool> get hasInstallPermission =>
      Permission.requestInstallPackages.isGranted;
  Future<bool> requestInstallPermission() async =>
      (await Permission.requestInstallPackages.request()).isGranted;

  Future<bool> openPackage(File package) async {
    if (Platform.isAndroid) {
      return (await OpenFilex.open(
            package.path,
            type: 'application/vnd.android.package-archive',
          )).type ==
          ResultType.done;
    }
    if (Platform.isMacOS) {
      return (await Process.run('/usr/bin/open', [package.path])).exitCode == 0;
    }
    if (Platform.isLinux && package.path.endsWith('.AppImage')) {
      await _run('chmod', ['u+x', package.path]);
      // Reveal the executable so the user can copy it to a writable location.
      return launchUrl(Uri.directory(package.parent.path));
    }
    return (await OpenFilex.open(package.path)).type == ResultType.done;
  }

  Future<bool> openLink(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  Future<bool> openPackageOrFolder(File package) async {
    try {
      if (await openPackage(package)) return true;
    } on ProcessException catch (e) {
      debugPrint('Update package opener: $e');
    }
    return openLink(package.parent.uri);
  }

  Future<void> _run(String executable, List<String> args) async {
    final r = await Process.run(executable, args);
    if (r.exitCode != 0) {
      throw ProcessException(executable, args, r.stderr.toString(), r.exitCode);
    }
  }

  Future<void> _stageMac(
    File dmg,
    Directory stage,
    String target,
    String version,
  ) async {
    final mount = await Directory.systemTemp.createTemp('kelivo-dmg-');
    var mounted = false;
    try {
      try {
        await _run('/usr/bin/hdiutil', [
          'attach',
          '-nobrowse',
          '-readonly',
          '-mountpoint',
          mount.path,
          dmg.path,
        ]);
      } on ProcessException catch (e) {
        throw UpdateImageUnavailable(e);
      }
      mounted = true;
      final app = Directory(p.join(mount.path, 'kelivo.app'));
      final source = await app.exists() ? app : mount;
      final info = p.join(source.path, 'Contents', 'Info.plist');
      Future<String> field(String plist, String key) async {
        final r = await Process.run('/usr/libexec/PlistBuddy', [
          '-c',
          'Print :$key',
          plist,
        ]);
        if (r.exitCode != 0) {
          throw const InvalidUpdatePackage('Invalid app bundle');
        }
        return r.stdout.toString().trim();
      }

      if (await field(info, 'CFBundleShortVersionString') != version ||
          await field(info, 'CFBundleIdentifier') !=
              await field(
                p.join(target, 'Contents', 'Info.plist'),
                'CFBundleIdentifier',
              )) {
        throw const InvalidUpdatePackage('Unexpected app bundle');
      }
      await _run('/usr/bin/ditto', [source.path, p.join(stage.path, 'new')]);
    } finally {
      try {
        if (mounted) await _detach(mount);
        await mount.delete();
      } on Exception catch (e) {
        // Cleanup must not turn an invalid bundle into a manual-install offer
        // or discard an independently staged, valid replacement.
        debugPrint('Update disk image cleanup: $e');
      }
    }
  }

  Future<void> _detach(Directory mount) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _run('/usr/bin/hdiutil', ['detach', mount.path]);
        return;
      } on ProcessException {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }
    // This is our own read-only mount. ditto and all plist reads have finished.
    await _run('/usr/bin/hdiutil', ['detach', '-force', mount.path]);
  }

  // PowerShell can start but fail to load the script or locate the installed
  // copy. Keep Kelivo alive until the helper has opened our process handle.
  @visibleForTesting
  static Future<bool> startWindowsHelper(
    String powershell,
    List<String> args,
    File package, {
    required Directory stage,
    required bool Function() mayRestart,
  }) async {
    final failure = File('${package.path}.failed');
    // If the helper disappears after handoff, reopening the old version
    // must offer the downloaded package instead of repeating the restart.
    await failure.writeAsString('Windows update did not finish.', flush: true);
    // Windows PowerShell needs the normal hidden console and redirected
    // pipes during startup. The helper can outlive Kelivo's explicit exit.
    final helper = await Process.start(
      powershell,
      args,
      workingDirectory: package.parent.path,
    );
    const decoder = Utf8Decoder(allowMalformed: true);
    final errors = helper.stderr.transform(decoder).listen(debugPrint);
    final output = StreamIterator(
      helper.stdout.transform(decoder).transform(const LineSplitter()),
    );
    var committed = false;
    try {
      final hasOutput = await output.moveNext().timeout(
        const Duration(seconds: 30),
      );
      if (!hasOutput || output.current != 'KELIVO_READY') {
        final reason = hasOutput
            ? output.current
            : 'exit code ${await helper.exitCode.timeout(const Duration(seconds: 5))}';
        throw StateError(
          'Windows update helper did not confirm startup: $reason',
        );
      }
      if (!mayRestart()) {
        await failure.delete();
        return false;
      }
      // The helper checks this after Kelivo exits. A file in the unique
      // staging directory survives the parent closing its standard streams.
      await File(p.join(stage.path, 'install.request')).create(exclusive: true);
      committed = true;
      return true;
    } finally {
      if (!committed) helper.kill();
      await helper.stdin.close();
      await output.cancel();
      await errors.cancel();
    }
  }

  /// Returns false if a reply started while preparing the replacement.
  Future<bool> handoff(
    UpdatePlatform platform,
    File package,
    String version, {
    required bool Function() mayRestart,
  }) async {
    final target = platform.target;
    final targetPath = _targetPath(platform)!;
    final win =
        target == UpdateTarget.windowsSetup ||
        target == UpdateTarget.windowsPortable;
    final stage = await Directory(
      win ? package.parent.path : p.dirname(targetPath),
    ).createTemp('.kelivo-update-');
    var handedOff = false;
    try {
      final helperName = win ? 'windows.ps1' : 'replace.sh';
      final script = File(p.join(stage.path, helperName));
      await script.writeAsString(
        await rootBundle.loadString('assets/update/$helperName'),
        flush: true,
      );
      final failure = '${package.path}.failed';
      final powershell = p.join(
        Platform.environment['SystemRoot'] ?? r'C:\Windows',
        'System32',
        'WindowsPowerShell',
        'v1.0',
        'powershell.exe',
      );
      List<String> windowsArgs(String mode) => [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        script.path,
        '$pid',
        targetPath,
        package.path,
        stage.path,
        mode,
        failure,
        version,
      ];
      switch (target) {
        case UpdateTarget.macos:
          await _stageMac(package, stage, targetPath, version);
        case UpdateTarget.linuxAppImage:
          final staged = await package.copy(p.join(stage.path, 'new'));
          await _run('chmod', ['u+x', staged.path]);
        case UpdateTarget.windowsPortable:
          try {
            await _run(powershell, windowsArgs('extract'));
          } on ProcessException catch (e) {
            if (e.errorCode == 2) {
              throw const InvalidUpdatePackage('Invalid portable ZIP');
            }
            rethrow;
          }
        case UpdateTarget.windowsSetup:
          break;
        default:
          throw UnsupportedError('No desktop installer for $target');
      }
      if (!mayRestart()) return false;
      if (win) {
        handedOff = await startWindowsHelper(
          powershell,
          windowsArgs(
            target == UpdateTarget.windowsSetup ? 'setup' : 'portable',
          ),
          package,
          stage: stage,
          mayRestart: mayRestart,
        );
        return handedOff;
      }
      // The AppImage mount disappears when this process exits. The helper and
      // the replacement must resolve system tools outside the old mount.
      final env = Map.of(Platform.environment);
      if (target == UpdateTarget.linuxAppImage) {
        final appDir = env.remove('APPDIR');
        env.remove('APPIMAGE');
        if (appDir != null && appDir.isNotEmpty) {
          for (final key in [
            'PATH',
            'LD_LIBRARY_PATH',
            'GTK_PATH',
            'GTK_IM_MODULE_FILE',
            'GST_PLUGIN_PATH',
            'GST_PLUGIN_SYSTEM_PATH_1_0',
          ]) {
            final value = env[key];
            if (value == null) continue;
            final kept = value
                .split(':')
                .where((entry) => entry != appDir && !p.isWithin(appDir, entry))
                .join(':');
            if (kept.isEmpty) {
              env.remove(key);
            } else {
              env[key] = kept;
            }
          }
        }
      }
      await Process.start(
        '/bin/sh',
        [script.path, '$pid', targetPath, stage.path, target.name, failure],
        workingDirectory: package.parent.path,
        includeParentEnvironment: false,
        environment: env,
        mode: ProcessStartMode.detached,
      );
      handedOff = true;
      return true;
    } finally {
      if (!handedOff) await stage.delete(recursive: true);
    }
  }
}
