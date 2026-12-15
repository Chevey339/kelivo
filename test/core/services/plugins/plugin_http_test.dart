import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_http.dart';

const _permission = 'https://example.com/*';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final FutureOr<ResponseBody> Function(RequestOptions options, List<int> body)
  respond;
  final requests = <RequestOptions>[];
  final bodies = <List<int>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = await requestStream?.expand((chunk) => chunk).toList() ?? [];
    bodies.add(body);
    return respond(options, body);
  }

  @override
  void close({bool force = false}) {}
}

class _HangingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await (cancelFuture ?? Completer<void>().future);
    throw DioException(requestOptions: options, type: DioExceptionType.cancel);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('PluginHttpMediator', () {
    test(
      'denies network access by default without opening the adapter',
      () async {
        final adapter = _okAdapter();
        await expectLater(
          _fetch(adapter, permissions: []),
          _error('not granted'),
        );
        expect(adapter.requests, isEmpty);
      },
    );

    test(
      'wildcard grants allow requests and normalize method and headers',
      () async {
        final adapter = _okAdapter(text: 'created', status: 201);
        final response = await _fetch(
          adapter,
          method: 'post',
          headers: const {'Content-Type': 'text/plain', 'Accept': 'text/plain'},
          body: 'hello',
        );
        expect(response.status, 201);
        expect(response.body, 'created');
        expect(response.finalUri, Uri.parse('https://example.com/resource'));
        expect(adapter.requests.single.method, 'POST');
        expect(adapter.requests.single.headers['content-type'], 'text/plain');
        expect(adapter.requests.single.headers['accept'], 'text/plain');
        expect(adapter.bodies.single, [104, 101, 108, 108, 111]);
      },
    );

    test('matches both the HTTPS origin and granted path', () async {
      final deniedAdapter = _okAdapter();
      await expectLater(
        _fetch(deniedAdapter, permissions: const ['https://example.com/api/*']),
        _error('not granted'),
      );
      expect(deniedAdapter.requests, isEmpty);

      final allowedAdapter = _okAdapter();
      final response = await _fetch(
        allowedAdapter,
        permissions: const ['https://example.com/api/*'],
        uri: 'https://example.com/api/items',
      );
      expect(response.body, 'ok');
    });

    test('rejects non-HTTPS URLs and URL userinfo before transport', () async {
      final adapter = _okAdapter();
      await expectLater(
        _fetch(adapter, uri: 'http://example.com/resource'),
        _error('HTTPS'),
      );
      await expectLater(
        _fetch(adapter, uri: 'https://user:pass@example.com/resource'),
        _error('HTTPS'),
      );
      expect(adapter.requests, isEmpty);
    });

    test(
      'enforces method, header, and request-body limits before transport',
      () async {
        final adapter = _okAdapter();
        final mediator = PluginHttpMediator(
          adapterFactory: () => adapter,
          resolver: _publicDns,
          maxHeaderCount: 1,
          maxRequestBodyBytes: 4,
        );
        Future<PluginHttpResponse> request({
          String method = 'GET',
          Map<String, String> headers = const {},
          String? body,
        }) => mediator.fetch(
          pluginId: 'plugin',
          permissions: const [_permission],
          method: method,
          uri: Uri.parse('https://example.com/resource'),
          headers: headers,
          body: body,
        );

        await expectLater(request(method: 'TRACE'), _error('method'));
        await expectLater(
          request(headers: const {'accept': 'a', 'range': 'bytes=0-1'}),
          _error('Too many'),
        );
        await expectLater(
          request(headers: const {'authorization': 'secret'}),
          _error('not allowed'),
        );
        await expectLater(
          request(
            headers: {
              'accept': 'x' * (PluginHttpMediator.maxHeaderValueBytes + 1),
            },
          ),
          _error('Invalid request header value'),
        );
        await expectLater(request(body: '12345'), _error('size limit'));
        expect(adapter.requests, isEmpty);
      },
    );

    test(
      'joins bounded response chunks and rejects streamed overflow',
      () async {
        final bounded = _Adapter(
          (_, _) => _chunks(200, [
            [49, 50],
            [51, 52, 53],
          ]),
        );
        expect((await _fetch(bounded, maxResponseBodyBytes: 5)).body, '12345');

        final overflow = _Adapter(
          (_, _) => _chunks(200, [
            [49, 50, 51],
            [52, 53, 54],
          ]),
        );
        await expectLater(
          _fetch(overflow, maxResponseBodyBytes: 5),
          _error('Response body exceeds'),
        );
      },
    );

    test('reauthorizes every redirect target', () async {
      final adapter = _Adapter(
        (_, _) => _chunks(
          302,
          [],
          headers: {
            'location': ['https://other.example/private'],
          },
        ),
      );
      await expectLater(_fetch(adapter), _error('not granted'));
      expect(adapter.requests, hasLength(1));
    });

    test('follows a permitted redirect and returns the final URI', () async {
      var lookups = 0;
      Future<List<InternetAddress>> resolver(String host) async {
        lookups++;
        return [InternetAddress('93.184.216.34')];
      }

      final adapter = _Adapter((options, _) {
        if (options.uri.path == '/resource') {
          return _chunks(
            307,
            [],
            headers: {
              'location': ['/next'],
            },
          );
        }
        return ResponseBody.fromString('redirected', 200);
      });
      final response = await _fetch(adapter, resolver: resolver);
      expect(response.body, 'redirected');
      expect(response.finalUri, Uri.parse('https://example.com/next'));
      expect(adapter.requests, hasLength(2));
      expect(lookups, 2);
    });

    test('stops after three redirects', () async {
      final adapter = _Adapter((options, _) {
        final path = options.uri.path;
        final step = path == '/resource'
            ? 0
            : int.parse(path.substring('/step'.length));
        return _chunks(
          302,
          [],
          headers: {
            'location': ['/step${step + 1}'],
          },
        );
      });
      await expectLater(_fetch(adapter), _error('Too many'));
      expect(adapter.requests, hasLength(4));
    });

    test('applies the timeout across a stalled transport', () async {
      final mediator = PluginHttpMediator(
        adapterFactory: _HangingAdapter.new,
        resolver: _publicDns,
        timeout: const Duration(milliseconds: 20),
      );
      await expectLater(
        mediator.fetch(
          pluginId: 'plugin',
          permissions: const [_permission],
          method: 'GET',
          uri: Uri.parse('https://example.com/resource'),
        ),
        _error('timed out'),
      );
    });

    test(
      'revalidates DNS on redirect and blocks a rebound private address',
      () async {
        var lookups = 0;
        Future<List<InternetAddress>> resolver(String host) async => [
          InternetAddress(++lookups == 1 ? '93.184.216.34' : '127.0.0.1'),
        ];
        final adapter = _Adapter(
          (_, _) => _chunks(
            302,
            [],
            headers: {
              'location': ['/next'],
            },
          ),
        );
        await expectLater(
          _fetch(adapter, resolver: resolver),
          _error('not public'),
        );
        expect(lookups, 2);
        expect(adapter.requests, hasLength(1));
      },
    );

    test(
      'rejects a hostname when any resolved address is non-public',
      () async {
        Future<List<InternetAddress>> resolver(String host) async => [
          InternetAddress('93.184.216.34'),
          InternetAddress('10.0.0.1'),
        ];
        final adapter = _okAdapter();
        await expectLater(
          _fetch(adapter, resolver: resolver),
          _error('not public'),
        );
        expect(adapter.requests, isEmpty);
      },
    );
  });

  group('isPublicPluginAddress', () {
    test(
      'rejects private, loopback, special IPv6, and mapped private addresses',
      () {
        const blocked = [
          '0.0.0.0',
          '10.0.0.1',
          '127.0.0.1',
          '169.254.169.254',
          '224.0.0.1',
          '::',
          '::1',
          'fc00::1',
          'fe80::1',
          'ff02::1',
          '2001:db8::1',
          '2002::1',
          '64:ff9b::1',
          '::ffff:127.0.0.1',
        ];
        for (final value in blocked) {
          expect(
            isPublicPluginAddress(InternetAddress(value)),
            isFalse,
            reason: value,
          );
        }
        expect(isPublicPluginAddress(InternetAddress('8.8.8.8')), isTrue);
        expect(
          isPublicPluginAddress(InternetAddress('2606:4700:4700::1111')),
          isTrue,
        );
        expect(
          isPublicPluginAddress(InternetAddress('::ffff:8.8.8.8')),
          isTrue,
        );
      },
    );
  });
}

Future<List<InternetAddress>> _publicDns(String host) async => [
  InternetAddress('93.184.216.34'),
];

_Adapter _okAdapter({String text = 'ok', int status = 200}) =>
    _Adapter((_, _) => ResponseBody.fromString(text, status));

ResponseBody _chunks(
  int status,
  List<List<int>> chunks, {
  Map<String, List<String>> headers = const {},
}) => ResponseBody(
  Stream.fromIterable(chunks.map(Uint8List.fromList)),
  status,
  headers: headers,
);

Future<PluginHttpResponse> _fetch(
  _Adapter adapter, {
  List<String> permissions = const [_permission],
  String method = 'GET',
  Map<String, String> headers = const {},
  String? body,
  String uri = 'https://example.com/resource',
  int maxResponseBodyBytes = 1024 * 1024,
  PluginHttpAddressResolver resolver = _publicDns,
}) =>
    PluginHttpMediator(
      adapterFactory: () => adapter,
      resolver: resolver,
      maxResponseBodyBytes: maxResponseBodyBytes,
    ).fetch(
      pluginId: 'plugin',
      permissions: permissions,
      method: method,
      uri: Uri.parse(uri),
      headers: headers,
      body: body,
    );

Matcher _error(String fragment) => throwsA(
  isA<PluginHttpException>().having(
    (error) => error.message,
    'message',
    contains(fragment),
  ),
);
