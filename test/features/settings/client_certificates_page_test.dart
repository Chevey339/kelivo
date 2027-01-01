import 'dart:convert';

import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/network/client_certificates.dart';
import 'package:Kelivo/features/provider/pages/provider_network_page.dart';
import 'package:Kelivo/features/settings/pages/client_certificates_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/business_test_harness.dart';
import '../../support/client_certificate_fixtures.dart';

void main() {
  tearDown(() => ClientCertificates.replaceAll(const []));

  testWidgets('renaming a certificate updates its stored name', (tester) async {
    final app = await _pumpApp(tester, const ClientCertificatesPage());

    expect(find.text('Test client'), findsOneWidget);
    await tester.tap(find.byTooltip('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Office gateway');
    await tester.pump();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();

    expect(app.settings.clientCertificates.single.name, 'Office gateway');
    expect(find.text('Office gateway'), findsOneWidget);
  });

  testWidgets(
    'deleting a certificate clears the providers and MCP servers using it',
    (tester) async {
      final app = await _pumpApp(tester, const ClientCertificatesPage());

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Providers and MCP servers that use "Test client"'),
        findsOneWidget,
      );
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();

      expect(app.settings.clientCertificates, isEmpty);
      expect(
        app.settings.getProviderConfig('Gateway').clientCertificateId,
        isNull,
      );
      expect(app.mcp.getById('remote')!.clientCertificateId, isNull);
      expect(find.text('No client certificates imported'), findsOneWidget);
    },
  );

  testWidgets('provider network page selects and clears a certificate', (
    tester,
  ) async {
    final app = await _pumpApp(
      tester,
      const ProviderNetworkPage(
        providerKey: 'Other',
        providerDisplayName: 'Other',
      ),
    );

    await tester.scrollUntilVisible(find.text('Client Certificate'), 200);
    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test client').last);
    await tester.pumpAndSettle();
    expect(
      app.settings.getProviderConfig('Other').clientCertificateId,
      'gateway',
    );

    await tester.tap(find.text('Test client'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('None').last);
    await tester.pumpAndSettle();
    expect(app.settings.getProviderConfig('Other').clientCertificateId, isNull);
  });
}

class _App {
  const _App(this.settings, this.mcp);

  final SettingsProvider settings;
  final McpProvider mcp;
}

Future<_App> _pumpApp(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final harness = await createBusinessTestHarness();
  final settings = SettingsProvider(harness.preferences);
  final mcp = McpProvider(preferences: harness.preferences);
  addTearDown(mcp.dispose);
  addTearDown(settings.dispose);
  await settings.loaded;
  await settings.addClientCertificate(fixtureCertificate('gateway'));
  await settings.setProviderConfig(
    'Gateway',
    settings
        .getProviderConfig('Gateway')
        .copyWith(clientCertificateId: 'gateway'),
  );
  await mcp.replaceAllFromJson(
    jsonEncode({
      'mcpServers': {
        'remote': {
          'name': 'Remote',
          'type': 'streamableHttp',
          'baseUrl': 'https://mcp.example.com/mcp',
          'clientCertificateId': 'gateway',
          'isActive': false,
        },
      },
    }),
  );
  expect(mcp.getById('remote')!.clientCertificateId, 'gateway');
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: mcp),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _App(settings, mcp);
}
