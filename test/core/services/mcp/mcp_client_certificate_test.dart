import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/providers/mcp_provider.dart';
import 'package:Kelivo/core/services/mcp/mcp_oauth_service.dart';
import 'package:Kelivo/core/services/network/client_certificates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mcp_client/mcp_client.dart' as mcp;

import '../../../support/client_certificate_fixtures.dart';

void main() {
  tearDown(() => ClientCertificates.replaceAll(const []));

  test('remote server configs keep the certificate reference', () {
    final remote = McpServerConfig(
      id: 'remote',
      enabled: true,
      name: 'Remote',
      transport: McpTransportType.http,
      url: 'https://mcp.example.com/mcp',
      clientCertificateId: 'gateway',
    );
    final json = remote.toJson();
    expect(McpServerConfig.fromJson(json).clientCertificateId, 'gateway');
    expect(
      () => BusinessSettingsRouter.normalizeAndRoute({
        'mcp_servers_v1': jsonEncode([json]),
      }),
      returnsNormally,
    );
    expect(
      remote.copyWith(clearClientCertificate: true).clientCertificateId,
      isNull,
    );
    expect(
      McpServerConfig(
        id: 'local',
        enabled: true,
        name: 'Local',
        transport: McpTransportType.stdio,
        command: 'server',
        clientCertificateId: 'gateway',
      ).clientCertificateId,
      isNull,
    );
  });

  test('Streamable HTTP presents the certificate on POST and GET', () async {
    final streamOpened = Completer<void>();
    final server = await MutualTlsServer.start(
      handler: (request) async {
        final response = request.response;
        if (request.method == 'GET') {
          response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType('text', 'event-stream')
            ..bufferOutput = false
            ..write(': open\n\n');
          await response.flush();
          if (!streamOpened.isCompleted) streamOpened.complete();
          return;
        }
        final message = jsonDecode(await utf8.decodeStream(request)) as Map;
        response.headers.set('MCP-Session-Id', 'session');
        if (message['id'] == null) {
          response.statusCode = HttpStatus.accepted;
        } else {
          response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode({
                'jsonrpc': '2.0',
                'id': message['id'],
                'result': <String, Object>{},
              }),
            );
        }
        await response.close();
      },
    );
    addTearDown(server.close);
    registerFixtureCertificate('mcp');

    final transport = await mcp.McpClient.createTransport(
      mcp.TransportConfig.streamableHttp(
        baseUrl: '${server.url}/mcp',
        terminateOnClose: false,
        securityContext: ClientCertificates.contextFor('mcp'),
      ),
    );
    addTearDown(transport.close);
    final reply = transport.onMessage.first;
    await transport.send({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}).done;
    expect((await reply.timeout(const Duration(seconds: 5)) as Map)['id'], 1);
    await transport.send({
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    }).done;
    await streamOpened.future.timeout(const Duration(seconds: 5));

    expect(server.subjects, hasLength(greaterThanOrEqualTo(3)));
    expect(server.subjects, everyElement(contains('Kelivo Test Client')));
  });

  test('SSE presents the certificate on the stream and on POST', () async {
    final server = await MutualTlsServer.start(
      handler: (request) async {
        final response = request.response;
        if (request.method == 'GET') {
          response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType('text', 'event-stream')
            ..bufferOutput = false
            ..write('event: endpoint\ndata: /messages\n\n');
          await response.flush();
          return;
        }
        await request.drain<void>();
        response.statusCode = HttpStatus.accepted;
        await response.close();
      },
    );
    addTearDown(server.close);
    registerFixtureCertificate('mcp');

    final transport = await mcp.McpClient.createTransport(
      mcp.TransportConfig.sse(
        serverUrl: '${server.url}/sse',
        securityContext: ClientCertificates.contextFor('mcp'),
      ),
    );
    addTearDown(transport.close);
    await transport.send({'jsonrpc': '2.0', 'id': 1, 'method': 'ping'}).done;

    expect(server.subjects, hasLength(2));
    expect(server.subjects, everyElement(contains('Kelivo Test Client')));
  });

  test('specialized SSE variants refuse a certificate', () async {
    await expectLater(
      mcp.McpClient.createTransport(
        mcp.TransportConfig.sse(
          serverUrl: 'https://127.0.0.1:1/sse',
          bearerToken: 'token',
          securityContext: SecurityContext(),
        ),
      ),
      throwsA(isA<UnsupportedError>()),
    );
  });

  test('OAuth discovery uses the certificate only at the MCP origin', () async {
    const endpoint = 'https://mcp.example.com/mcp';
    const issuer = 'https://auth.example.com';
    final viaCertificate = <Uri>[];
    final viaDefault = <Uri>[];
    http.Response answer(http.Request request) {
      if (request.url.host == 'auth.example.com') {
        return http.Response(
          jsonEncode({
            'issuer': issuer,
            'authorization_endpoint': '$issuer/authorize',
            'token_endpoint': '$issuer/token',
            'code_challenge_methods_supported': ['S256'],
          }),
          200,
        );
      }
      if (request.url.toString() == endpoint) {
        return http.Response('', 401);
      }
      return http.Response(
        jsonEncode({
          'resource': endpoint,
          'authorization_servers': [issuer],
        }),
        200,
      );
    }

    final service = McpOAuthService(
      httpClient: MockClient((request) async {
        viaDefault.add(request.url);
        return answer(request);
      }),
    );
    addTearDown(service.dispose);

    final discovery = await service.discover(
      endpoint,
      serverClient: McpOAuthServerClient(
        Uri.parse(endpoint),
        () => MockClient((request) async {
          viaCertificate.add(request.url);
          return answer(request);
        }),
      ),
    );

    expect(discovery.authorizationServer.toString(), issuer);
    expect(viaCertificate, isNotEmpty);
    expect(viaCertificate.every((uri) => uri.host == 'mcp.example.com'), true);
    expect(viaDefault, isNotEmpty);
    expect(viaDefault.every((uri) => uri.host == 'auth.example.com'), true);
  });
}
