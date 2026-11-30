import 'dart:io';

import 'package:Kelivo/core/services/update/update_installer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  final powershell = Platform.isWindows
      ? p.join(
          Platform.environment['SystemRoot']!,
          'System32',
          'WindowsPowerShell',
          'v1.0',
          'powershell.exe',
        )
      : Platform.environment['KELIVO_TEST_POWERSHELL'];
  final script = File('assets/update/windows.ps1').absolute;
  for (final scenario in [
    'installed',
    'allUsers',
    'cancelled',
    'wrongDirectory',
    'unregistered',
    'busy',
  ]) {
    test('Windows Setup handoff: $scenario', () async {
      final dir = await Directory.systemTemp.createTemp('kelivo update ');
      addTearDown(() async {
        // Windows keeps the helper's working directory locked until it exits.
        final deadline = Stopwatch()..start();
        while (true) {
          try {
            await dir.delete(recursive: true);
            return;
          } on FileSystemException {
            if (deadline.elapsed >= const Duration(seconds: 5)) rethrow;
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
      });
      final stage = await Directory(p.join(dir.path, 'stage')).create();
      final package = await File(p.join(dir.path, 'test setup.exe')).create();
      final failure = File('${package.path}.failed');
      final launch = File(p.join(dir.path, 'relaunched'));
      // Run the shipped script in a real PowerShell process. Substitute only
      // the machine's registry, UAC/Setup and the graphical app being launched.
      final wrapper = File(p.join(dir.path, 'machine.ps1'));
      await wrapper.writeAsString(r'''
param($ScriptPath, $AppPid, $Exe, $PackagePath, $StageDir, $FailurePath, $Case)
# The CI runner may not have an E: volume. Only path resolution uses the
# drive; all test files and launch receipts are written in the temp directory.
if (!(Get-PSDrive -Name E -ErrorAction SilentlyContinue)) {
  New-PSDrive -Name E -PSProvider FileSystem -Root (Split-Path $PackagePath) | Out-Null
}
$installDir = Split-Path -Parent $Exe
$hiveWithE = if ($Case -eq 'allUsers') { 'HKLM:' } else { 'HKCU:' }
function Get-ItemProperty {
  param($Path, $Name, $ErrorAction)
  if ($Case -ne 'unregistered' -and $Path.StartsWith($hiveWithE)) {
    [pscustomobject]@{UninstallString = '"' + (Join-Path $installDir 'unins000.exe') + '"'}
  } else {
    [pscustomobject]@{UninstallString = '"C:\Other Kelivo\unins000.exe"'}
  }
}
function Get-Item {
  param($LiteralPath)
  if ($LiteralPath -ne $Exe) { throw 'Version read from wrong directory' }
  $patch = if ($Case -eq 'wrongDirectory') { 7 } else { 8 }
  [pscustomobject]@{VersionInfo = @{ProductMajorPart = 1; ProductMinorPart = 3; ProductBuildPart = $patch}}
}
function Start-Process {
  param($FilePath, $ArgumentList, [switch]$PassThru, $WorkingDirectory)
  if ($FilePath -eq $PackagePath) {
    $scopeArg = if ($Case -eq 'allUsers') { '/ALLUSERS' } else { '/CURRENTUSER' }
    if (!$ArgumentList.Contains($scopeArg) -or
        !$ArgumentList.Contains('/DIR="' + $installDir + '"') -or
        $ArgumentList.Contains('/RELAUNCH')) { throw 'Incorrect Setup arguments' }
    if ($Case -eq 'cancelled') { throw 'UAC cancelled' }
    $result = [pscustomobject]@{ExitCode = 0}
    $result | Add-Member ScriptMethod WaitForExit {}
    return $result
  }
  if ($FilePath -ne $Exe -or $WorkingDirectory -ne $installDir) { throw 'Unexpected executable' }
  [IO.File]::AppendAllText((Join-Path (Split-Path $PackagePath) 'relaunched'), '1')
}
& $ScriptPath $AppPid $Exe $PackagePath $StageDir setup $FailurePath '1.3.8'
''');
      final exitRequest = File(p.join(dir.path, 'exit-parent'));
      final parent = await Process.start(
        powershell!,
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'while (![IO.File]::Exists($env:KELIVO_TEST_EXIT_FILE)) { Start-Sleep -Milliseconds 50 }',
        ],
        environment: {'KELIVO_TEST_EXIT_FILE': exitRequest.path},
      );
      addTearDown(() => parent.kill());
      final handoff = UpdateInstaller.startWindowsHelper(
        powershell,
        [
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          wrapper.path,
          script.path,
          '${parent.pid}',
          r'E:\Applications\Kelivo Test\kelivo.exe',
          package.path,
          stage.path,
          failure.path,
          scenario,
        ],
        package,
        stage: stage,
        mayRestart: () => scenario != 'busy',
      );
      if (scenario == 'unregistered') {
        await expectLater(handoff, throwsStateError);
        expect(await failure.readAsString(), contains('registered'));
      } else {
        expect(await handoff, scenario != 'busy');
        expect(await failure.exists(), scenario != 'busy');
      }
      expect(await launch.exists(), false);
      await exitRequest.create();
      await parent.exitCode.timeout(const Duration(seconds: 10));
      if (scenario == 'busy' || scenario == 'unregistered') return;
      final watch = Stopwatch()..start();
      while (await stage.exists() &&
          watch.elapsed < const Duration(seconds: 10)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(
        await stage.exists(),
        false,
        reason: await failure.exists() ? await failure.readAsString() : null,
      );
      expect(await launch.readAsString(), '1');
      final failed = scenario == 'cancelled' || scenario == 'wrongDirectory';
      expect(await package.exists(), failed);
      expect(await failure.exists(), failed);
      if (scenario == 'cancelled') {
        expect(await failure.readAsString(), contains('UAC cancelled'));
      } else if (scenario == 'wrongDirectory') {
        expect(await failure.readAsString(), contains('found 1.3.7'));
      }
    }, skip: powershell == null);
  }
}
