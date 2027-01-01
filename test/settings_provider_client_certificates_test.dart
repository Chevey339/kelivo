import 'dart:convert';

import 'package:Kelivo/core/database/backup_content_filter.dart';
import 'package:Kelivo/core/database/business_data.dart';
import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/models/backup_scope.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/network/client_certificates.dart';
import 'package:Kelivo/features/provider/widgets/share_provider_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/business_test_harness.dart';
import 'support/client_certificate_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => ClientCertificates.replaceAll(const []));

  test(
    'certificates persist as entities and reload into the registry',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;

      await settings.addClientCertificate(fixtureCertificate('gateway'));
      await settings.renameClientCertificate('gateway', 'Office gateway');

      final rows = (await harness.repository.readSnapshot())
          .entities[BusinessEntityKind.clientCertificate]!;
      expect(rows.map((row) => row.id), ['gateway']);

      final reloaded = SettingsProvider(
        BusinessPreferences(harness.repository),
      );
      await reloaded.loaded;
      expect(reloaded.clientCertificates.single.name, 'Office gateway');
      expect(
        reloaded.clientCertificates.single.data,
        fixtureCertificate('gateway').data,
      );
      expect(ClientCertificates.contextFor('gateway'), isNotNull);
    },
  );

  test('removing a certificate clears providers that used it', () async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    await settings.loaded;
    await settings.addClientCertificate(fixtureCertificate('gateway'));
    await settings.setProviderConfig(
      'Gateway',
      settings
          .getProviderConfig('Gateway')
          .copyWith(clientCertificateId: 'gateway'),
    );

    await settings.removeClientCertificate('gateway');

    expect(settings.clientCertificates, isEmpty);
    expect(settings.getProviderConfig('Gateway').clientCertificateId, isNull);
    expect(
      () => ClientCertificates.contextFor('gateway'),
      throwsA(isA<ClientCertificateException>()),
    );
  });

  test('a certificate without key material is not a valid entity', () {
    expect(
      () => BusinessSettingsRouter.normalizeAndRoute({
        'client_certificates_v1': jsonEncode([
          {'id': 'gateway', 'name': 'Gateway'},
        ]),
      }),
      throwsFormatException,
    );
  });

  test('certificates travel with the providers backup category', () {
    expect(
      BackupContentFilter.categoryForKey(
        BusinessEntityKind.clientCertificate.sourceKey,
      ),
      BackupCategory.providers,
    );
  });

  test('provider share links drop the certificate reference', () {
    final config = ProviderConfig(
      id: 'p',
      enabled: true,
      name: 'Gateway',
      apiKey: '',
      baseUrl: 'https://gateway.example',
      oauthProvider: OAuthProvider.chatgpt,
      clientCertificateId: 'gateway',
    );
    expect(
      ProviderConfig.fromJson(config.toJson()).clientCertificateId,
      'gateway',
    );
    final code = encodeProviderConfig(config);
    final shared =
        jsonDecode(
              utf8.decode(
                base64Decode(code.substring('ai-provider:v1:'.length)),
              ),
            )
            as Map;
    expect(shared['config'], isNot(contains('clientCertificateId')));
  });
}
