import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/models/client_certificate.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/network/client_certificates.dart';
import 'package:Kelivo/core/services/network/provider_http_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../../support/client_certificate_fixtures.dart';

void main() {
  tearDown(() => ClientCertificates.replaceAll(const []));

  for (final file in ['client.p12', 'client_legacy.p12', 'client.pem']) {
    test('$file loads as a client identity', () {
      final password = file.endsWith('.p12') ? fixturePassword : '';
      expect(
        ClientCertificates.createContext(fixtureBytes(file), password),
        isA<SecurityContext>(),
      );
    });
  }

  test('a wrong PKCS#12 password is rejected', () {
    expect(
      () =>
          ClientCertificates.createContext(fixtureBytes('client.p12'), 'wrong'),
      throwsA(isA<TlsException>()),
    );
  });

  test('no certificate id means the default context', () {
    expect(ClientCertificates.contextFor(null), isNull);
  });

  test('an unknown certificate id fails instead of connecting without', () {
    expect(
      () => ClientCertificates.contextFor('missing'),
      throwsA(isA<ClientCertificateException>()),
    );
  });

  test('a stored certificate with a broken password reports its name', () {
    ClientCertificates.replaceAll([
      ClientCertificate(
        id: 'broken',
        name: 'Gateway',
        data: Uint8List.fromList(fixtureBytes('client.p12')),
        password: 'wrong',
      ),
    ]);
    expect(
      () => ClientCertificates.contextFor('broken'),
      throwsA(
        isA<ClientCertificateException>().having(
          (error) => error.message,
          'message',
          contains('Gateway'),
        ),
      ),
    );
  });

  test('provider requests present the selected certificate', () async {
    final server = await MutualTlsServer.start();
    addTearDown(server.close);
    registerFixtureCertificate('gateway');
    final client = providerHttpClient(
      ProviderConfig(
        id: 'p',
        enabled: true,
        name: 'Gateway',
        apiKey: '',
        baseUrl: server.url,
        clientCertificateId: 'gateway',
      ),
    );
    addTearDown(client.close);

    final response = await client.get(Uri.parse('${server.url}/v1/models'));

    expect(response.statusCode, 200);
    expect(server.subjects, [contains('Kelivo Test Client')]);
  });

  test('a provider whose certificate is gone fails the request', () async {
    final client = providerHttpClient(
      ProviderConfig(
        id: 'p',
        enabled: true,
        name: 'Gateway',
        apiKey: '',
        baseUrl: 'https://127.0.0.1:1',
        clientCertificateId: 'deleted',
      ),
    );
    addTearDown(client.close);

    await expectLater(
      client.get(Uri.parse('https://127.0.0.1:1/v1/models')),
      throwsA(
        isA<http.ClientException>().having(
          (error) => error.message,
          'message',
          contains('Client certificate deleted not found'),
        ),
      ),
    );
  });
}
