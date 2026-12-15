import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_runtime.dart';

PluginRuntimeRequest _request(
  String source, {
  String? toolName = 'tool',
  Map<String, Object?> arguments = const {},
  Map<String, Object?> config = const {},
  Set<String> tools = const {'tool'},
}) => PluginRuntimeRequest(
  pluginId: 'com.example.test',
  source: source,
  toolName: toolName,
  arguments: arguments,
  config: config,
  tools: tools,
);

PluginRuntime _runtime({
  PluginHostCallback? host,
  Duration timeout = const Duration(seconds: 5),
  PluginRuntimeLimits limits = const PluginRuntimeLimits(),
}) => PluginRuntime(
  host: host ?? (_) async => null,
  timeout: timeout,
  limits: limits,
);

Matcher _throwsKind(PluginRuntimeExceptionKind kind, [String? needle]) =>
    throwsA(
      isA<PluginRuntimeException>()
          .having((e) => e.kind, 'kind', kind)
          .having(
            (e) => e.message,
            'message',
            needle == null ? anything : contains(needle),
          ),
    );

void main() {
  group('PluginRuntime', () {
    test('runs a synchronous tool and captures console output', () async {
      final result = await _runtime().invoke(
        _request(
          '''
          globalThis.exports = {
            tools: {
              tool(args) {
                console.log('hello', args.name);
                return { greeting: 'hi ' + args.name };
              },
            },
          };
        ''',
          arguments: {'name': 'Ada'},
        ),
      );
      expect(result.value, {'greeting': 'hi Ada'});
      expect(result.output, ['hello Ada']);
    });

    test('awaits storage host calls over the worker boundary', () async {
      final store = <String, Object?>{};
      final calls = <PluginHostRequest>[];
      final runtime = _runtime(
        host: (request) async {
          calls.add(request);
          switch (request.method) {
            case 'storage.get':
              return store[request.arguments['key']];
            case 'storage.set':
              store[request.arguments['key'] as String] =
                  request.arguments['value'];
              return null;
            case 'storage.delete':
              store.remove(request.arguments['key']);
              return null;
            default:
              throw StateError('unexpected host method');
          }
        },
      );
      final result = await runtime.invoke(
        _request(
          '''
          exports.tools = {
            async tool(args) {
              await kelivo.storage.set(args.key, args.value);
              return kelivo.storage.get(args.key);
            },
          };
        ''',
          arguments: {'key': 'greeting', 'value': 'stored'},
        ),
      );
      expect(result.value, 'stored');
      expect(store, {'greeting': 'stored'});
      expect(calls.map((c) => c.pluginId).toSet(), {'com.example.test'});
      expect(calls.map((c) => c.method), ['storage.set', 'storage.get']);
    });

    test('passes flattened http.fetch arguments to the host', () async {
      PluginHostRequest? seen;
      final runtime = _runtime(
        host: (request) async {
          seen = request;
          return {'status': 200, 'body': 'ok'};
        },
      );
      final result = await runtime.invoke(
        _request(
          '''
          exports.tools = {
            async tool() {
              return kelivo.http.fetch('https://example.com/a', {
                method: 'POST',
                headers: {'X-Test': '1'},
                body: 'payload',
              });
            },
          };
        ''',
          tools: const {'tool'},
        ),
      );
      expect((result.value as Map)['status'], 200);
      expect(seen?.method, 'http.fetch');
      expect(seen?.arguments['url'], 'https://example.com/a');
      expect(seen?.arguments['method'], 'POST');
      expect(seen?.arguments['body'], 'payload');
      expect(seen?.arguments['options'], isNull);
      expect(seen?.arguments['headers'], isA<Map>());
    });

    test('validates exports and runs activate without a tool', () async {
      final runtime = _runtime();
      final result = await runtime.invoke(
        _request(
          '''
          exports.activate = (config) => ({ activatedWith: config.mode });
          exports.tools = {tool: () => null};
        ''',
          toolName: null,
          config: {'mode': 'on'},
        ),
      );
      expect(result.value, {'activatedWith': 'on'});
    });

    test('rejects missing and undeclared tool exports', () async {
      final runtime = _runtime();
      await expectLater(
        runtime.invoke(_request("exports = {tools: {}};")),
        _throwsKind(PluginRuntimeExceptionKind.export, 'Missing export'),
      );
      await expectLater(
        runtime.invoke(
          _request("exports.tools = {tool: () => 1, extra: () => 2};"),
        ),
        _throwsKind(PluginRuntimeExceptionKind.export, 'Undeclared export'),
      );
      await expectLater(
        runtime.invoke(
          _request("exports.tools = {tool: () => 1};", toolName: 'nope'),
        ),
        _throwsKind(PluginRuntimeExceptionKind.export, 'not declared'),
      );
    });

    test(
      'maps a host failure to the host kind even when caught in JS',
      () async {
        final runtime = _runtime(
          host: (_) async => throw StateError('denied by host'),
        );
        await expectLater(
          runtime.invoke(
            _request('''
            exports.tools = {
              async tool() {
                try {
                  await kelivo.storage.get('k');
                } catch (e) {
                  return 'caught:' + e.message;
                }
                return 'unreachable';
              },
            };
          '''),
          ),
          _throwsKind(
            PluginRuntimeExceptionKind.host,
            'Plugin host call failed',
          ),
        );
      },
    );

    test('rejects oversized source, arguments, result, and output', () async {
      final sourceLimited = _runtime(
        limits: const PluginRuntimeLimits(maxSourceBytes: 32),
      );
      await expectLater(
        sourceLimited.invoke(
          _request('// ${'x' * 64}', toolName: null, tools: const {}),
        ),
        _throwsKind(PluginRuntimeExceptionKind.result, 'source exceeds'),
      );
      final argumentLimited = _runtime(
        limits: const PluginRuntimeLimits(
          maxSourceBytes: 256,
          maxArgumentBytes: 32,
        ),
      );
      await expectLater(
        argumentLimited.invoke(
          _request(
            "exports.tools = {tool: () => 1};",
            arguments: {'data': 'x' * 80},
          ),
        ),
        _throwsKind(PluginRuntimeExceptionKind.result, 'arguments exceed'),
      );
      final resultLimited = _runtime(
        limits: const PluginRuntimeLimits(
          maxSourceBytes: 256,
          maxResultBytes: 64,
        ),
      );
      await expectLater(
        resultLimited.invoke(
          _request("exports.tools = {tool: () => 'x'.repeat(200)};"),
        ),
        _throwsKind(PluginRuntimeExceptionKind.result, 'result exceeds'),
      );
      final outputLimited = _runtime(
        limits: const PluginRuntimeLimits(
          maxSourceBytes: 256,
          maxOutputBytes: 32,
        ),
      );
      await expectLater(
        outputLimited.invoke(
          _request(
            "exports.tools = {tool: () => { console.log('x'.repeat(200)); return 1; }};",
          ),
        ),
        _throwsKind(PluginRuntimeExceptionKind.result, 'output exceeds'),
      );
    });

    test('interrupts an infinite loop at the deadline', () async {
      final runtime = _runtime(timeout: const Duration(milliseconds: 300));
      final stopwatch = Stopwatch()..start();
      await expectLater(
        runtime.invoke(
          _request('exports.tools = {tool: () => { while (true) {} }};'),
        ),
        _throwsKind(PluginRuntimeExceptionKind.timeout),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('maps memory exhaustion to the memory kind', () async {
      final runtime = _runtime(
        limits: const PluginRuntimeLimits(maxMemoryBytes: 1024 * 1024),
      );
      await expectLater(
        runtime.invoke(
          _request(
            "exports.tools = {tool: () => new ArrayBuffer(64 * 1024 * 1024).byteLength};",
          ),
        ),
        _throwsKind(PluginRuntimeExceptionKind.memory),
      );
    });

    test('maps an unbounded recursive call to the memory kind', () async {
      final runtime = _runtime(
        limits: const PluginRuntimeLimits(maxStackBytes: 64 * 1024),
      );
      await expectLater(
        runtime.invoke(
          _request(
            "exports.tools = {tool: () => { const f = () => f(); return f(); }};",
          ),
        ),
        _throwsKind(PluginRuntimeExceptionKind.memory),
      );
    });

    test('uses a fresh runtime per invocation', () async {
      const source = '''
        globalThis.counter = (globalThis.counter || 0) + 1;
        exports.tools = {tool: () => globalThis.counter};
      ''';
      final runtime = _runtime();
      final first = await runtime.invoke(_request(source));
      final second = await runtime.invoke(_request(source));
      expect(first.value, 1);
      expect(second.value, 1);
    });
  });
}
