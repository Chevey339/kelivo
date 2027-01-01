import 'dart:io';

import '../../models/client_certificate.dart';

class ClientCertificateException implements Exception {
  const ClientCertificateException(this.message);

  final String message;

  @override
  String toString() => 'ClientCertificateException: $message';
}

final class ClientCertificates {
  ClientCertificates._();

  static Map<String, ClientCertificate> _byId = const {};
  static final Map<String, SecurityContext> _contexts = {};

  static void replaceAll(Iterable<ClientCertificate> certificates) {
    _byId = {
      for (final certificate in certificates) certificate.id: certificate,
    };
    _contexts.clear();
  }

  static SecurityContext createContext(List<int> data, String password) =>
      SecurityContext(withTrustedRoots: true)
        ..useCertificateChainBytes(data, password: password)
        ..usePrivateKeyBytes(data, password: password);

  static SecurityContext? contextFor(String? id) {
    if (id == null) return null;
    final certificate = _byId[id];
    if (certificate == null) {
      throw ClientCertificateException('Client certificate $id not found');
    }
    try {
      return _contexts[id] ??= createContext(
        certificate.data,
        certificate.password,
      );
    } on TlsException catch (error) {
      throw ClientCertificateException(
        'Client certificate "${certificate.name}" cannot be loaded: '
        '${error.osError?.message ?? error.message}',
      );
    }
  }
}
