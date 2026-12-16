import "support/business_test_harness.dart";
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';

const _fixtureFontPath = 'test/fixtures/fonts/JetBrainsMono-Regular.ttf';

class _FakePathProviderPlatform extends PathProviderPlatform {
  _FakePathProviderPlatform(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => '$path/cache';

  @override
  Future<String?> getTemporaryPath() async => '$path/tmp';
}

Future<File> _fixtureFontFile() async {
  final file = File(_fixtureFontPath);
  if (!await file.exists()) {
    fail('Missing test font fixture: $_fixtureFontPath');
  }
  return file;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsProvider local font persistence', () {
    late PathProviderPlatform previousPathProvider;
    late Directory tempDir;

    setUp(() async {
      previousPathProvider = PathProviderPlatform.instance;
      tempDir = await Directory.systemTemp.createTemp('kelivo_font_test_');
      PathProviderPlatform.instance = _FakePathProviderPlatform(tempDir.path);
    });

    tearDown(() async {
      PathProviderPlatform.instance = previousPathProvider;
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'the terminal font is independent across import, restart and reset',
      () async {
        const key = 'display_terminal_font_local_path_v1';
        final harness = await createBusinessTestHarness();
        final settings = SettingsProvider(harness.preferences);
        addTearDown(settings.dispose);
        await settings.loaded;
        await settings.setAppFontSystemFamily('App');
        await settings.setCodeFontSystemFamily('Code');
        expect(settings.terminalFontFamily, isNull);

        final source = await _fixtureFontFile();
        expect(
          await settings.setTerminalFontFromLocal(
            path: source.path,
            licenseText: 'Terminal license',
          ),
          isTrue,
        );
        final saved = harness.preferences.getString(key)!;
        expect(saved, startsWith('${tempDir.path}/fonts/'));
        expect(
          await File('$saved.license.txt').readAsString(),
          'Terminal license',
        );
        final family = settings.terminalFontFamily;
        expect(family, isNotEmpty);
        final copy = settings.copyWith();
        expect(copy.terminalFontFamily, family);
        copy.dispose();

        final invalid = await File(
          '${tempDir.path}/invalid.ttf',
        ).writeAsString('invalid');
        expect(
          await settings.setTerminalFontFromLocal(path: invalid.path),
          isFalse,
        );
        expect(settings.terminalFontFamily, family);
        expect(harness.preferences.getString(key), saved);
        final prefs = BusinessPreferences(harness.repository);
        final restored = SettingsProvider(prefs);
        addTearDown(restored.dispose);
        await restored.loaded;
        expect(restored.terminalFontFamily, isNotEmpty);
        expect(restored.codeFontFamily, 'Code');
        expect(restored.appFontFamily, 'App');
        await restored.clearTerminalFont();
        expect(restored.terminalFontFamily, isNull);
        expect(restored.codeFontFamily, 'Code');
        expect(restored.appFontFamily, 'App');
        expect(prefs.containsKey(key), isFalse);
        expect(
          await Directory('${tempDir.path}/fonts').list().toList(),
          isEmpty,
        );
      },
    );

    test('a missing terminal font resets only its own selection', () async {
      const key = 'display_terminal_font_local_path_v1';
      final harness = await createBusinessTestHarness(
        initial: {
          key: '${tempDir.path}/fonts/missing.ttf',
          'display_code_font_family_v1': 'Code',
        },
      );
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(settings.terminalFontFamily, isNull);
      expect(settings.codeFontFamily, 'Code');
      expect(harness.preferences.containsKey(key), isFalse);
    });

    test('local font import stores managed copy path', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;

      final sourceFile = await _fixtureFontFile();

      await settings.setAppFontFromLocal(path: sourceFile.path);

      final prefs = harness.preferences;
      final storedPath = prefs.getString('display_app_font_local_path_v1');
      expect(storedPath, isNotNull);
      expect(storedPath, startsWith('${tempDir.path}/fonts/'));
      expect(await File(storedPath!).exists(), isTrue);
      expect(storedPath, isNot(sourceFile.path));
      expect(prefs.getString('display_app_font_local_alias_v1'), isNotEmpty);
    });

    test(
      'downloaded font and license survive reload and clear together',
      () async {
        final harness = await createBusinessTestHarness(initial: {});
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        final sourceFile = await _fixtureFontFile();
        expect(
          await settings.setAppFontFromLocal(
            path: sourceFile.path,
            licenseText: 'Example license',
          ),
          isTrue,
        );
        final path = harness.preferences.getString(
          'display_app_font_local_path_v1',
        )!;
        expect(
          await File('$path.license.txt').readAsString(),
          'Example license',
        );
        final restored = SettingsProvider(harness.preferences);
        await restored.loaded;
        expect(restored.appFontLocalAlias, isNotEmpty);
        expect(await File(path).exists(), isTrue);
        await restored.clearAppFont();
        expect(await File(path).exists(), isFalse);
        expect(await File('$path.license.txt').exists(), isFalse);
      },
    );

    test(
      'failed code font import retains current font and removes new license',
      () async {
        final harness = await createBusinessTestHarness(initial: {});
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        expect(
          await settings.setCodeFontFromLocal(
            path: (await _fixtureFontFile()).path,
            licenseText: 'Valid license',
          ),
          isTrue,
        );
        final path = harness.preferences.getString(
          'display_code_font_local_path_v1',
        )!;
        final invalid = File('${tempDir.path}/broken.ttf');
        await invalid.writeAsString('broken');
        expect(
          await settings.setCodeFontFromLocal(
            path: invalid.path,
            licenseText: 'Rejected license',
          ),
          isFalse,
        );
        expect(
          harness.preferences.getString('display_code_font_local_path_v1'),
          path,
        );
        expect(await File('$path.license.txt').readAsString(), 'Valid license');
        expect(await Directory('${tempDir.path}/fonts').list().length, 2);
      },
    );

    test(
      'switching downloaded fonts to system families removes files and licenses',
      () async {
        final harness = await createBusinessTestHarness(initial: {});
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        final source = (await _fixtureFontFile()).path;
        await settings.setAppFontFromLocal(
          path: source,
          licenseText: 'App license',
        );
        await settings.setCodeFontFromLocal(
          path: source,
          licenseText: 'Code license',
        );
        await settings.setAppFontSystemFamily('Arial');
        await settings.setCodeFontSystemFamily('Courier');
        expect(settings.appFontFamily, 'Arial');
        expect(settings.codeFontFamily, 'Courier');
        expect(
          await Directory('${tempDir.path}/fonts').list().toList(),
          isEmpty,
        );
      },
    );

    test('replacing local font removes previous managed copy', () async {
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      final sourceFile = await _fixtureFontFile();

      await settings.setAppFontFromLocal(path: sourceFile.path);
      final prefs = harness.preferences;
      final firstPath = prefs.getString('display_app_font_local_path_v1');
      expect(firstPath, isNotNull);
      expect(await File(firstPath!).exists(), isTrue);

      await settings.setAppFontFromLocal(path: sourceFile.path);
      final secondPath = prefs.getString('display_app_font_local_path_v1');
      expect(secondPath, isNotNull);
      expect(secondPath, isNot(firstPath));
      expect(await File(secondPath!).exists(), isTrue);
      expect(await File(firstPath).exists(), isFalse);
    });

    test(
      'clearing a shared font keeps the file until the terminal also releases it',
      () async {
        final harness = await createBusinessTestHarness(initial: {});
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        final sourceFile = await _fixtureFontFile();

        await settings.setAppFontFromLocal(path: sourceFile.path);
        final prefs = harness.preferences;
        final appPath = prefs.getString('display_app_font_local_path_v1');
        expect(appPath, isNotNull);
        final sharedPath = appPath!;
        final appFamily = prefs.getString('display_app_font_family_v1')!;
        final appAlias = prefs.getString('display_app_font_local_alias_v1')!;

        await prefs.setString('display_app_font_family_v1', appFamily);
        await prefs.setBool('display_app_font_is_google_v1', false);
        await prefs.setString('display_app_font_local_path_v1', sharedPath);
        await prefs.setString('display_app_font_local_alias_v1', appAlias);
        await prefs.setString(
          'display_code_font_family_v1',
          'kelivo_local_code_123',
        );
        await prefs.setBool('display_code_font_is_google_v1', false);
        await prefs.setString('display_code_font_local_path_v1', sharedPath);
        await prefs.setString(
          'display_terminal_font_local_path_v1',
          sharedPath,
        );
        await prefs.setString(
          'display_code_font_local_alias_v1',
          'kelivo_local_code_123',
        );
        final sharedSettings = SettingsProvider(harness.preferences);
        await sharedSettings.loaded;

        await sharedSettings.clearAppFont();

        expect(await File(sharedPath).exists(), isTrue);
        await sharedSettings.clearCodeFont();
        expect(await File(sharedPath).exists(), isTrue);
        await sharedSettings.clearTerminalFont();
        expect(await File(sharedPath).exists(), isFalse);
      },
    );

    test('failed local font registration removes imported copy', () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      final invalidFont = File('${tempDir.path}/invalid.ttf');
      await invalidFont.writeAsString('not a font');

      await settings.setAppFontFromLocal(path: invalidFont.path);

      final prefs = harness.preferences;
      expect(prefs.getString('display_app_font_local_path_v1'), isNull);
      final fontsDir = Directory('${tempDir.path}/fonts');
      final entries = await fontsDir.exists()
          ? await fontsDir.list().toList()
          : const <FileSystemEntity>[];
      expect(entries, isEmpty);
    });

    test('invalid persisted local font does not expose stale alias', () async {
      final harness = await createBusinessTestHarness(
        initial: {
          'display_app_font_family_v1': 'kelivo_local_app_123',
          'display_app_font_is_google_v1': false,
          'display_app_font_local_path_v1':
              '/var/mobile/Containers/Data/Application/OLD/Documents/fonts/missing.ttf',
          'display_app_font_local_alias_v1': 'kelivo_local_app_123',
        },
      );
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;

      expect(settings.appFontLocalAlias, isNull);
      expect(settings.appFontFamily, isNull);
      final prefs = harness.preferences;
      expect(prefs.getString('display_app_font_local_alias_v1'), isNull);
      expect(prefs.getString('display_app_font_local_path_v1'), isNull);
    });

    test('legacy Google font flags are migrated and removed', () async {
      final harness = await createBusinessTestHarness(
        initial: {
          'display_app_font_family_v1': 'Courier',
          'display_app_font_is_google_v1': false,
          'display_code_font_family_v1': 'Roboto Mono',
          'display_code_font_is_google_v1': true,
        },
      );
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;

      expect(settings.appFontFamily, 'Courier');
      expect(settings.codeFontFamily, isNull);
      final prefs = harness.preferences;
      expect(prefs.containsKey('display_app_font_is_google_v1'), isFalse);
      expect(prefs.containsKey('display_code_font_is_google_v1'), isFalse);
      expect(prefs.getString('display_code_font_family_v1'), isNull);
    });

    test('persisted iOS sandbox font path is remapped on reload', () async {
      final sourceFile = await _fixtureFontFile();

      final fontsDir = Directory('${tempDir.path}/fonts');
      await fontsDir.create(recursive: true);
      final currentFont = File('${fontsDir.path}/SFNS.ttf');
      await currentFont.writeAsBytes(await sourceFile.readAsBytes());
      await SandboxPathResolver.init();

      final harness = await createBusinessTestHarness(
        initial: {
          'display_app_font_family_v1': 'kelivo_local_app_123',
          'display_app_font_is_google_v1': false,
          'display_app_font_local_path_v1':
              '/var/mobile/Containers/Data/Application/OLD/Documents/fonts/SFNS.ttf',
          'display_terminal_font_local_path_v1':
              '/var/mobile/Containers/Data/Application/OLD/Documents/fonts/SFNS.ttf',
          'display_app_font_local_alias_v1': 'kelivo_local_app_123',
        },
      );
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;

      expect(settings.appFontLocalAlias, isNotEmpty);
      expect(settings.appFontFamily, settings.appFontLocalAlias);
      expect(settings.terminalFontFamily, isNotEmpty);
      expect(settings.terminalFontFamily, isNot(settings.appFontFamily));
      final prefs = harness.preferences;
      expect(
        prefs.getString('display_terminal_font_local_path_v1'),
        currentFont.path,
      );
      expect(
        prefs.getString('display_app_font_local_path_v1'),
        currentFont.path,
      );
    });
  });
}
