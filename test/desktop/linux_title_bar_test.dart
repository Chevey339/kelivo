import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/linux_window_service.dart';
import 'package:Kelivo/desktop/desktop_window_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../support/business_test_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('window_manager');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method.startsWith('is')) return false;
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('legacy hidden preference maps to Hidden; stored mode wins', () {
    expect(
      LinuxWindowService.resolveTitleBarMode(
        storedMode: 'appDrawn',
        legacyHidden: true,
      ),
      LinuxTitleBarMode.appDrawn,
    );
    expect(
      LinuxWindowService.resolveTitleBarMode(
        storedMode: 'unknown',
        legacyHidden: true,
      ),
      LinuxTitleBarMode.hidden,
    );
    expect(
      LinuxWindowService.resolveTitleBarMode(
        storedMode: null,
        legacyHidden: true,
      ),
      LinuxTitleBarMode.hidden,
    );
    expect(
      LinuxWindowService.resolveTitleBarMode(
        storedMode: 'system',
        legacyHidden: true,
      ),
      LinuxTitleBarMode.system,
    );
    expect(
      LinuxWindowService.resolveTitleBarMode(
        storedMode: null,
        legacyHidden: null,
      ),
      LinuxTitleBarMode.system,
    );
  });

  for (final mode in [null, ...LinuxTitleBarMode.values]) {
    testWidgets(
      'Linux applies the selected title bar before showing the window: $mode',
      (tester) async {
        final controller = DesktopWindowController.forTesting((_) {});
        addTearDown(() => windowManager.removeListener(controller));

        if (mode == null) {
          await controller.initializeAndShow(title: 'Kelivo');
        } else {
          await controller.initializeAndShow(
            title: 'Kelivo',
            linuxTitleBarMode: mode,
          );
        }
        await tester.pump();

        final titleCall = calls.singleWhere(
          (call) => call.method == 'setTitleBarStyle',
        );
        expect(
          titleCall.arguments['titleBarStyle'],
          (mode == null || mode == LinuxTitleBarMode.system)
              ? 'normal'
              : 'hidden',
        );
        expect(
          calls.indexOf(titleCall),
          lessThan(calls.indexWhere((call) => call.method == 'show')),
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );
  }

  testWidgets(
    'Linux switches, persists, and reloads its local title bar mode',
    (tester) async {
      final preferences = createBusinessTestPreferences();
      final settings = SettingsProvider(preferences);
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.system);

      await settings.setLinuxTitleBarMode(LinuxTitleBarMode.appDrawn);
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.appDrawn);
      expect(settings.copyWith().linuxTitleBarMode, LinuxTitleBarMode.appDrawn);
      final local = await SharedPreferences.getInstance();
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.appDrawn.name,
      );
      expect(local.getBool(LinuxWindowService.hideTitleBarKey), isNull);
      final reloaded = SettingsProvider(preferences);
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      expect(reloaded.linuxTitleBarMode, LinuxTitleBarMode.appDrawn);

      await reloaded.setLinuxTitleBarMode(LinuxTitleBarMode.hidden);
      expect(reloaded.linuxTitleBarMode, LinuxTitleBarMode.hidden);
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.hidden.name,
      );

      await reloaded.setLinuxTitleBarMode(LinuxTitleBarMode.system);
      expect(reloaded.linuxTitleBarMode, LinuxTitleBarMode.system);
      expect(
        local.getString(LinuxWindowService.titleBarModeKey),
        LinuxTitleBarMode.system.name,
      );
      expect(calls.map((call) => call.arguments['titleBarStyle']), [
        'hidden',
        'hidden',
        'normal',
      ]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('saving a mode removes the legacy hidden preference', (
    tester,
  ) async {
    final preferences = createBusinessTestPreferences(
      localInitial: {LinuxWindowService.hideTitleBarKey: true},
    );
    final settings = SettingsProvider(preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.linuxTitleBarMode, LinuxTitleBarMode.hidden);

    await settings.setLinuxTitleBarMode(LinuxTitleBarMode.appDrawn);
    final local = await SharedPreferences.getInstance();
    expect(
      local.getString(LinuxWindowService.titleBarModeKey),
      LinuxTitleBarMode.appDrawn.name,
    );
    expect(local.getBool(LinuxWindowService.hideTitleBarKey), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
    'native failure keeps the Linux setting and saved value unchanged',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      addTearDown(settings.dispose);
      await settings.loaded;
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'title_bar_failed');
      });

      await expectLater(
        settings.setLinuxTitleBarMode(LinuxTitleBarMode.appDrawn),
        throwsA(isA<PlatformException>()),
      );
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.system);
      final local = await SharedPreferences.getInstance();
      expect(local.getString(LinuxWindowService.titleBarModeKey), isNull);
      expect(local.getBool(LinuxWindowService.hideTitleBarKey), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'other platforms ignore the Linux preference and never change decorations',
    (tester) async {
      final settings = SettingsProvider(
        createBusinessTestPreferences(
          localInitial: {
            LinuxWindowService.titleBarModeKey: 'hidden',
            LinuxWindowService.hideTitleBarKey: true,
          },
        ),
      );
      addTearDown(settings.dispose);
      await settings.loaded;
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.system);

      await LinuxWindowService.setTitleBarMode(LinuxTitleBarMode.appDrawn);
      await settings.setLinuxTitleBarMode(LinuxTitleBarMode.hidden);

      expect(calls, isEmpty);
      expect(settings.linuxTitleBarMode, LinuxTitleBarMode.system);
      final local = await SharedPreferences.getInstance();
      expect(local.getString(LinuxWindowService.titleBarModeKey), 'hidden');
      expect(local.getBool(LinuxWindowService.hideTitleBarKey), isTrue);
    },
    variant: TargetPlatformVariant(
      TargetPlatform.values.where((p) => p != TargetPlatform.linux).toSet(),
    ),
  );
}
