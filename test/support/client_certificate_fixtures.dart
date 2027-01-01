import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/models/client_certificate.dart';
import 'package:Kelivo/core/services/network/client_certificates.dart';

const fixturePassword = 'kelivo-test';

List<int> fixtureBytes(String name) =>
    File('test/fixtures/client_certificates/$name').readAsBytesSync();

ClientCertificate fixtureCertificate(String id) => ClientCertificate(
  id: id,
  name: 'Test client',
  data: Uint8List.fromList(fixtureBytes('client.p12')),
  password: fixturePassword,
);

void registerFixtureCertificate(String id) {
  ClientCertificates.replaceAll([fixtureCertificate(id)]);
  ClientCertificates.contextFor(
    id,
  )!.setTrustedCertificatesBytes(fixtureBytes('ca.pem'));
}

class MutualTlsServer {
  MutualTlsServer._(this._server, this._handler) {
    _serving = _serve();
  }

  static Future<MutualTlsServer> start({
    Future<void> Function(HttpRequest request)? handler,
  }) async {
    final context = SecurityContext()
      ..useCertificateChainBytes(fixtureBytes('server.pem'))
      ..usePrivateKeyBytes(fixtureBytes('server.key'))
      ..setTrustedCertificatesBytes(fixtureBytes('ca.pem'))
      ..setClientAuthoritiesBytes(fixtureBytes('ca.pem'));
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      context,
      requestClientCertificate: true,
    );
    return MutualTlsServer._(server, handler);
  }

  final HttpServer _server;
  final Future<void> Function(HttpRequest request)? _handler;
  final List<String> subjects = [];
  late final Future<void> _serving;

  String get url => 'https://127.0.0.1:${_server.port}';

  Future<void> close() async {
    await _server.close(force: true);
    await _serving.timeout(const Duration(seconds: 1), onTimeout: () {});
  }

  Future<void> _serve() async {
    await for (final request in _server) {
      subjects.add(request.certificate?.subject ?? '');
      final handler = _handler;
      if (handler != null) {
        unawaited(handler(request));
        continue;
      }
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write('{}');
      await request.response.close();
    }
  }
}
