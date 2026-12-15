import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/features/plugins/pages/plugins_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/responsive/screen_type_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late PluginHostService service;
  late AppDatabase database;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('kelivo_plugins_pane_');
    database = AppDatabase(NativeDatabase.memory());
    await database.customSelect('SELECT 1;').getSingle();
    service = PluginHostService(
      store: ExtensionEntityStore(database),
      rootDirectory: Directory(p.join(tmp.path, 'plugins')),
    );
    await service.loaded;
  });

  tearDown(() async {
    service.dispose();
    await database.close();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Future<AppLocalizations> pumpPane(
    WidgetTester tester, {
    required double width,
    bool usePage = false,
  }) async {
    tester.view.physicalSize = Size(width, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PluginHostService>.value(value: service),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: usePage
              ? const PluginsPage()
              : const Scaffold(body: PluginsPane()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    return AppLocalizations.of(tester.element(find.byType(PluginsPane)))!;
  }

  testWidgets('empty state renders at mobile width', (tester) async {
    final l10n = await pumpPane(tester, width: 400);
    expect(find.byKey(PluginsPane.emptyKey), findsOneWidget);
    expect(find.text(l10n.pluginsEmptyTitle), findsOneWidget);
    expect(find.byKey(PluginsPane.importFileKey), findsOneWidget);
  });

  testWidgets('empty state renders at desktop width', (tester) async {
    final l10n = await pumpPane(tester, width: 1200);
    expect(find.byKey(PluginsPane.emptyKey), findsOneWidget);
    expect(find.text(l10n.pluginsTitle), findsOneWidget);
  });

  testWidgets('PluginsPage switches layout by width', (tester) async {
    final ctxWidth = await pumpPane(tester, width: 400, usePage: true);
    expect(ctxWidth.pluginsTitle, isNotEmpty);
    expect(find.byKey(PluginsPane.emptyKey), findsOneWidget);

    final desktopCtx = tester.element(find.byType(PluginsPane));
    expect(ResponsiveHelper.isMobile(desktopCtx), isTrue);

    await pumpPane(tester, width: 1200, usePage: true);
    final desktopElement = tester.element(find.byType(PluginsPane));
    expect(ResponsiveHelper.isDesktop(desktopElement), isTrue);
  });
}
