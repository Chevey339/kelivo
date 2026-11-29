import '../../support/business_test_harness.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Kelivo/core/providers/update_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/update/update_installer.dart';
import 'package:Kelivo/core/services/update/update_manifest.dart';
import 'package:Kelivo/features/update/widgets/update_card.dart';
import 'package:Kelivo/features/update/pages/update_details.dart';
import 'package:Kelivo/features/update/widgets/update_settings_section.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

class _Installer extends UpdateInstaller {
  int permissions = 0;
  @override
  Future<bool> get hasInstallPermission async => false;
  @override
  Future<bool> requestInstallPermission() async {
    permissions++;
    return true;
  }
}

class _Update extends UpdateProvider {
  _Update(UpdateTarget target) : super(installer: _Installer()) {
    platform = UpdatePlatform(target);
    currentVersion = '1.3.6';
    release = UpdateManifest(
      version: '1.3.7',
      build: 89,
      date: DateTime(2026, 11, 22),
      notes: {
        'en': [
          UpdateNoteSection('New', List.generate(40, (i) => 'Release note $i')),
        ],
        'zh': [
          const UpdateNoteSection('新功能', ['中文更新说明']),
        ],
      },
    );
    phase = UpdatePhase.available;
    check = UpdateCheck.found;
    total = 6000000;
  }
  bool storeOpened = false, forced = false;
  String? openedVersion;
  int installs = 0, downloads = 0;
  void setPhase(UpdatePhase p) {
    phase = p;
    notifyListeners();
  }

  @override
  Future<void> checkForUpdates({bool manual = false, String? country}) async {
    check = UpdateCheck.current;
    phase = UpdatePhase.idle;
    notifyListeners();
  }

  @override
  Future<void> download() async {
    downloads++;
    received = 3000000;
    setPhase(UpdatePhase.downloading);
  }

  @override
  void cancelDownload() => setPhase(UpdatePhase.available);
  @override
  Future<void> openRelease({bool store = false, UpdateManifest? info}) async {
    storeOpened = store;
    openedVersion = (info ?? release)?.version;
  }

  @override
  Future<void> install({
    bool interruptReplies = false,
    bool afterReplies = false,
  }) async {
    installs++;
    forced = interruptReplies;
  }
}

Future<void> _pumpUpdate(
  WidgetTester t,
  _Update u, {
  bool desktop = true,
  Locale locale = const Locale('en'),
  Widget? child,
  SettingsProvider? settings,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = desktop ? const Size(1000, 760) : const Size(390, 740);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<UpdateProvider>.value(value: u),
        if (settings != null) ChangeNotifierProvider.value(value: settings),
      ],
      child: MaterialApp(
        theme: ThemeData(
          platform: desktop ? TargetPlatform.macOS : TargetPlatform.android,
        ),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: SizedBox(
              width: desktop ? 260 : 350,
              child: child ?? UpdateCard(desktop: desktop),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'desktop card opens scrollable notes, downloads in place, continues in background and resumes',
    (t) async {
      final u = _Update(UpdateTarget.macos);
      await _pumpUpdate(t, u);
      await t.tap(find.text('New version 1.3.7'));
      await t.pumpAndSettle();
      expect(find.text('Kelivo 1.3.7'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      await t.drag(find.byType(ListView), const Offset(0, -1500));
      await t.pumpAndSettle();
      expect(find.text('Release note 39').hitTestable(), findsOneWidget);
      await t.tap(find.text('Download update'));
      await t.pumpAndSettle();
      expect(u.downloads, 1);
      expect(find.text('50% · 3.0 / 6.0 MB'), findsWidgets);
      await t.tap(find.text('Continue in background'));
      await t.pumpAndSettle();
      expect(find.text('Downloading 1.3.7'), findsOneWidget);
      u.setPhase(UpdatePhase.failed);
      await t.pumpAndSettle();
      await t.tap(find.text('Resume'));
      await t.pumpAndSettle();
      expect(u.downloads, 2);
      await t.tap(find.byTooltip('Cancel download'));
      await t.pumpAndSettle();
      expect(u.phase, UpdatePhase.available);
    },
  );
  testWidgets(
    'desktop restart choices protect active replies and a deferred restart can be cancelled',
    (t) async {
      final u = _Update(UpdateTarget.macos)
        ..phase = UpdatePhase.ready
        ..activeReplyCount = () => 2;
      await _pumpUpdate(t, u);
      await t.tap(find.text('Restart'));
      await t.pumpAndSettle();
      expect(find.text('2 replies are being generated'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(u.installs, 0);
      await t.tap(find.text('Restart'));
      await t.pumpAndSettle();
      await t.tap(find.text('Restart after replies finish'));
      await t.pumpAndSettle();
      expect(u.waitingForReplies, isTrue);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(u.waitingForReplies, isFalse);
      await t.tap(find.text('Restart'));
      await t.pumpAndSettle();
      await t.tap(find.text('Restart anyway'));
      await t.pumpAndSettle();
      expect(u.forced, isTrue);
    },
  );
  testWidgets(
    'manual desktop package and interrupted downloads have recovery actions',
    (t) async {
      final u = _Update(UpdateTarget.macos)..phase = UpdatePhase.manual;
      await _pumpUpdate(t, u);
      await t.tap(find.text('1.3.7 downloaded'));
      await t.pumpAndSettle();
      expect(find.text('Automatic installation unavailable'), findsOneWidget);
      await t.tap(find.text('Open package'));
      await t.pumpAndSettle();
      expect(u.installs, 1);
      u.setPhase(UpdatePhase.failed);
      await t.pumpAndSettle();
      expect(find.text('Download from the release page'), findsOneWidget);
      await t.tap(find.text('Resume download'));
      await t.pumpAndSettle();
      expect(u.downloads, 1);
    },
  );
  testWidgets('iOS opens the store from the mobile sheet with Chinese notes', (
    t,
  ) async {
    final u = _Update(UpdateTarget.appStore);
    await _pumpUpdate(
      t,
      u,
      desktop: false,
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    );
    await t.tap(find.byType(UpdateCard));
    await t.pumpAndSettle();
    expect(find.text('中文更新说明'), findsOneWidget);
    final l = AppLocalizations.of(t.element(find.text('中文更新说明')))!;
    await t.tap(find.text(l.appUpdateStore));
    await t.pumpAndSettle();
    expect(u.storeOpened, true);
    expect(u.downloads, 0);
  });
  testWidgets(
    'Android permission explanation can be dismissed and granted before handing off',
    (t) async {
      final u = _Update(UpdateTarget.android)..phase = UpdatePhase.ready;
      await _pumpUpdate(t, u, desktop: false);
      await t.tap(find.text('Install'));
      await t.pumpAndSettle();
      expect(find.text('Allow Kelivo to install updates'), findsOneWidget);
      await t.tap(find.text('Not now'));
      await t.pumpAndSettle();
      expect(u.installs, 0);
      await t.tap(find.text('Install'));
      await t.pumpAndSettle();
      await t.tap(find.text('Open settings'));
      await t.pumpAndSettle();
      expect((u.installer as _Installer).permissions, 1);
      expect(u.installs, 1);
    },
  );
  testWidgets(
    'About lets the user check manually with automatic checks disabled',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      await settings.setAutoCheckAppUpdates(false);
      final u = _Update(UpdateTarget.releasePage)
        ..phase = UpdatePhase.idle
        ..check = UpdateCheck.failed;
      await _pumpUpdate(
        t,
        u,
        child: const UpdateSettingsSection(),
        settings: settings,
        desktop: false,
      );
      expect(find.text('Could not reach the update server'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Up to date'), findsOneWidget);
      expect(settings.autoCheckAppUpdates, false);
    },
  );
  testWidgets(
    'updated notification action reads the installed release even after a newer check',
    (t) async {
      final u = _Update(UpdateTarget.macos);
      u.installed = u.release;
      u.previousVersion = '1.3.6';
      u.currentVersion = '1.3.7';
      u.release = UpdateManifest(
        version: '1.4.0',
        build: 90,
        date: DateTime(2026, 11, 29),
        notes: {'en': [], 'zh': []},
      );
      await _pumpUpdate(
        t,
        u,
        child: Builder(
          builder: (ctx) => TextButton(
            onPressed: () => showUpdateDetails(ctx, whatsNew: true),
            child: const Text('See what changed'),
          ),
        ),
      );
      await t.tap(find.text('See what changed'));
      await t.pumpAndSettle();
      expect(find.text('What’s new in Kelivo 1.3.7'), findsOneWidget);
      expect(find.text('1.3.6 → 1.3.7'), findsOneWidget);
      expect(find.text('Download update'), findsNothing);
      u.release = null;
      u.setPhase(UpdatePhase.idle);
      await t.pumpAndSettle();
      expect(find.text('What’s new in Kelivo 1.3.7'), findsOneWidget);
      await t.tap(find.text('See full release on GitHub'));
      await t.pumpAndSettle();
      expect(u.openedVersion, '1.3.7');
      await t.tap(find.text('Got it'));
      await t.pumpAndSettle();
      expect(find.text('See what changed'), findsOneWidget);
    },
  );

  testWidgets(
    'About delays the checking indicator, finishes its turn and opens the available release',
    (t) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      final u = _Update(UpdateTarget.macos)
        ..phase = UpdatePhase.idle
        ..check = UpdateCheck.idle;
      await _pumpUpdate(
        t,
        u,
        settings: settings,
        child: const UpdateSettingsSection(),
      );
      u.check = UpdateCheck.checking;
      u.setPhase(UpdatePhase.idle);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Checking…'), findsNothing);
      await t.pump(const Duration(milliseconds: 110));
      expect(find.text('Checking…'), findsOneWidget);
      u.check = UpdateCheck.found;
      u.setPhase(UpdatePhase.available);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Checking…'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text('1.3.7 available'), findsOneWidget);
      await t.tap(find.text('View'));
      await t.pumpAndSettle();
      expect(find.text('Kelivo 1.3.7'), findsOneWidget);
    },
  );
  testWidgets(
    'a withdrawn update dismisses open details and releases the modal barrier',
    (t) async {
      final u = _Update(UpdateTarget.macos);
      await _pumpUpdate(t, u);
      final barriers = find.byType(ModalBarrier).evaluate().length;
      await t.tap(find.text('New version 1.3.7'));
      await t.pumpAndSettle();
      expect(find.text('Kelivo 1.3.7'), findsOneWidget);
      u.release = null;
      u.setPhase(UpdatePhase.idle);
      await t.pumpAndSettle();
      expect(find.text('Kelivo 1.3.7'), findsNothing);
      expect(find.byType(ModalBarrier).evaluate().length, barriers);
    },
  );
}
