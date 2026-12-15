import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:quickjs_engine/quickjs_engine.dart';

/// Resource limits applied independently to every plugin invocation.
final class PluginRuntimeLimits {
  const PluginRuntimeLimits({
    this.maxSourceBytes = 512 * 1024,
    this.maxArgumentBytes = 64 * 1024,
    this.maxResultBytes = 256 * 1024,
    this.maxOutputBytes = 64 * 1024,
    this.maxMemoryBytes = 16 * 1024 * 1024,
    this.maxStackBytes = 1024 * 1024,
  }) : assert(maxSourceBytes > 0),
       assert(maxArgumentBytes > 0),
       assert(maxResultBytes > 0),
       assert(maxOutputBytes > 0),
       assert(maxMemoryBytes > 0),
       assert(maxStackBytes > 0);

  final int maxSourceBytes;
  final int maxArgumentBytes;
  final int maxResultBytes;
  final int maxOutputBytes;
  final int maxMemoryBytes;
  final int maxStackBytes;
}

final class PluginRuntimeRequest {
  const PluginRuntimeRequest({
    required this.pluginId,
    required this.source,
    this.toolName,
    this.arguments = const {},
    this.config = const {},
    this.tools = const {},
  });

  final String pluginId;
  final String source;

  /// Null validates the exports and runs `exports.activate`, when present.
  final String? toolName;
  final Map<String, Object?> arguments;
  final Map<String, Object?> config;

  /// Tool names declared by the plugin manifest.
  final Set<String> tools;
}

final class PluginRuntimeResult {
  const PluginRuntimeResult({required this.value, required this.output});

  final Object? value;
  final List<String> output;
}

final class PluginHostRequest {
  const PluginHostRequest({
    required this.pluginId,
    required this.method,
    required this.arguments,
  });

  final String pluginId;

  /// One of storage.get, storage.set, storage.delete, or http.fetch.
  final String method;
  final Map<String, Object?> arguments;
}

typedef PluginHostCallback =
    Future<Object?> Function(PluginHostRequest request);

enum PluginRuntimeExceptionKind { timeout, memory, export, host, result }

final class PluginRuntimeException implements Exception {
  const PluginRuntimeException(this.kind, this.message, {this.cause});

  final PluginRuntimeExceptionKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => 'PluginRuntimeException(${kind.name}): $message';
}

/// Executes plugin source in a disposable QuickJS worker isolate.
final class PluginRuntime {
  PluginRuntime({
    required this.host,
    this.timeout = const Duration(seconds: 5),
    this.limits = const PluginRuntimeLimits(),
  }) {
    if (timeout <= Duration.zero) {
      throw ArgumentError.value(timeout, 'timeout', 'Must be positive');
    }
  }

  final PluginHostCallback host;
  final Duration timeout;
  final PluginRuntimeLimits limits;

  Future<PluginRuntimeResult> invoke(PluginRuntimeRequest request) async {
    _validateRequest(request);
    final receivePort = ReceivePort();
    final completer = Completer<PluginRuntimeResult>();
    Isolate? isolate;
    Timer? timer;

    void finish(void Function() complete) {
      if (completer.isCompleted) return;
      timer?.cancel();
      receivePort.close();
      isolate?.kill(priority: Isolate.immediate);
      complete();
    }

    receivePort.listen((message) async {
      if (completer.isCompleted) return;
      if (message is List && message.length == 2) {
        finish(
          () => completer.completeError(
            PluginRuntimeException(
              PluginRuntimeExceptionKind.host,
              'Plugin worker failed: ${message[0]}',
            ),
            StackTrace.fromString(message[1].toString()),
          ),
        );
        return;
      }
      if (message is! Map) return;
      switch (message['type']) {
        case 'hostRequest':
          final port = message['replyPort'];
          if (port is! SendPort) return;
          final id = message['id'];
          Object? value;
          String? error;
          try {
            value = await host(
              PluginHostRequest(
                pluginId: request.pluginId,
                method: message['method'] as String,
                arguments: _stringKeyedMap(message['arguments']),
              ),
            );
            jsonEncode(value);
          } catch (e) {
            error = e.toString();
          }
          if (!completer.isCompleted) {
            port.send({
              'type': 'hostResponse',
              'id': id,
              if (error == null) 'value': value else 'error': error,
            });
          }
        case 'result':
          finish(
            () => completer.complete(
              PluginRuntimeResult(
                value: message['value'],
                output: (message['output'] as List).cast<String>(),
              ),
            ),
          );
        case 'error':
          final kind =
              PluginRuntimeExceptionKind.values.asNameMap()[message['kind']] ??
              PluginRuntimeExceptionKind.result;
          finish(
            () => completer.completeError(
              PluginRuntimeException(kind, message['message'] as String),
            ),
          );
      }
    });

    try {
      isolate = await Isolate.spawn(
        _runWorker,
        {
          'port': receivePort.sendPort,
          'source': request.source,
          'toolName': request.toolName,
          'arguments': request.arguments,
          'config': request.config,
          'tools': request.tools.toList(),
          'timeoutMs': timeout.inMilliseconds.clamp(1, 0x7fffffffffffffff),
          'maxResultBytes': limits.maxResultBytes,
          'maxOutputBytes': limits.maxOutputBytes,
          'maxMemoryBytes': limits.maxMemoryBytes,
          'maxStackBytes': limits.maxStackBytes,
        },
        onError: receivePort.sendPort,
        errorsAreFatal: true,
      );
    } catch (e) {
      receivePort.close();
      throw PluginRuntimeException(
        PluginRuntimeExceptionKind.host,
        'Could not start plugin worker: $e',
        cause: e,
      );
    }

    // Backstop only: the worker enforces the real deadline natively
    // (QuickJS interrupt at timeout) and reports a structured timeout.
    // Wait a grace period past timeout before killing the worker so the
    // native interrupt unwinds JS cleanly; killing a worker still inside
    // the native loop leaves a dangling FFI callback that crashes VM
    // shutdown. A wedged native call is still bounded by this timer.
    final grace = Duration(
      milliseconds: (timeout.inMilliseconds * 0.5).clamp(500, 2000).toInt(),
    );
    timer = Timer(timeout + grace, () {
      finish(
        () => completer.completeError(
          const PluginRuntimeException(
            PluginRuntimeExceptionKind.timeout,
            'Plugin invocation exceeded its deadline',
          ),
        ),
      );
    });
    return completer.future;
  }

  void _validateRequest(PluginRuntimeRequest request) {
    if (request.pluginId.isEmpty) {
      throw ArgumentError.value(
        request.pluginId,
        'pluginId',
        'Must not be empty',
      );
    }
    if (utf8.encode(request.source).length > limits.maxSourceBytes) {
      throw PluginRuntimeException(
        PluginRuntimeExceptionKind.result,
        'Plugin source exceeds ${limits.maxSourceBytes} bytes',
      );
    }
    final toolName = request.toolName;
    if (toolName != null && !request.tools.contains(toolName)) {
      throw PluginRuntimeException(
        PluginRuntimeExceptionKind.export,
        'Tool $toolName is not declared by the manifest',
      );
    }
    try {
      final argumentBytes = utf8.encode(
        jsonEncode({'arguments': request.arguments, 'config': request.config}),
      );
      if (argumentBytes.length > limits.maxArgumentBytes) {
        throw PluginRuntimeException(
          PluginRuntimeExceptionKind.result,
          'Plugin arguments exceed ${limits.maxArgumentBytes} bytes',
        );
      }
    } on JsonUnsupportedObjectError catch (e) {
      throw PluginRuntimeException(
        PluginRuntimeExceptionKind.result,
        'Plugin arguments must be JSON-compatible',
        cause: e,
      );
    }
  }
}

Map<String, Object?> _stringKeyedMap(Object? value) {
  if (value is! Map) return const {};
  return value.map((key, value) => MapEntry(key.toString(), value));
}

final class _WorkerFailure implements Exception {
  const _WorkerFailure(this.kind, this.message);
  final String kind;
  final String message;

  @override
  String toString() => message;
}

String _nativeFailureKind(Object error) {
  final message = error.toString().toLowerCase();
  if (message.contains('plugin host call failed:') ||
      message.contains('malformed host request') ||
      message.contains('unsupported host method')) {
    return PluginRuntimeExceptionKind.host.name;
  }
  if (message.contains('out of memory') ||
      message.contains('memory limit') ||
      message.contains('stack overflow') ||
      message.contains('maximum call stack')) {
    return PluginRuntimeExceptionKind.memory.name;
  }
  if (message.contains('interrupt') ||
      message == 'interrupted' ||
      message.startsWith('interrupted\n') ||
      message.contains('timeout')) {
    return PluginRuntimeExceptionKind.timeout.name;
  }
  return PluginRuntimeExceptionKind.result.name;
}

JsEvalResult _evaluate(
  JavascriptRuntime runtime,
  String source, {
  String failureKind = 'result',
}) {
  final result = runtime.evaluate(source);
  if (result.isError) {
    final nativeKind = _nativeFailureKind(result.stringResult);
    throw _WorkerFailure(
      nativeKind == 'result' ? failureKind : nativeKind,
      result.stringResult,
    );
  }
  return result;
}

const _hostBootstrap = r'''
globalThis.exports = globalThis.exports || {};
globalThis.kelivo = (() => {
  let nextId = 0;
  function call(method, args) {
    return sendMessage('kelivo', JSON.stringify({
      id: ++nextId,
      method,
      arguments: args,
    }));
  }
  return Object.freeze({
    storage: Object.freeze({
      get: key => call('storage.get', {key}),
      set: (key, value) => call('storage.set', {key, value}),
      delete: key => call('storage.delete', {key}),
    }),
    http: Object.freeze({
      fetch: (url, options = {}) => call('http.fetch', {
        url,
        method: options.method,
        headers: options.headers,
        body: options.body,
      }),
    }),
  });
})();
''';

Future<void> _runWorker(Map<Object?, Object?> config) async {
  final mainPort = config['port'] as SendPort;
  final hostResponses = ReceivePort();
  JavascriptRuntime? runtime;
  Timer? pump;
  final pending = <int, Completer<Object?>>{};
  final output = <String>[];
  var outputBytes = 0;
  var outputExceeded = false;
  var hostCallFailed = false;

  try {
    runtime = QuickJsRuntime2(
      timeout: config['timeoutMs'] as int,
      memoryLimit: config['maxMemoryBytes'] as int,
      stackSize: config['maxStackBytes'] as int,
      hostPromiseRejectionHandler: (_) {},
    );
    final engine = runtime;
    JavascriptRuntime.channelFunctionsRegistered[engine
        .getEngineInstanceId()]!['ConsoleLog'] = (dynamic value) {
      if (outputExceeded) return;
      final values = value is List ? value : [value];
      final line = values.skip(1).map((value) => '$value').join(' ');
      outputBytes += utf8.encode(line).length + 1;
      if (outputBytes > (config['maxOutputBytes'] as int)) {
        outputExceeded = true;
        return;
      }
      output.add(line);
    };

    hostResponses.listen((message) {
      if (message is! Map || message['type'] != 'hostResponse') return;
      final completer = pending.remove(message['id']);
      if (completer == null) return;
      final error = message['error'];
      if (error != null) {
        hostCallFailed = true;
        completer.completeError(
          _WorkerFailure('host', 'Plugin host call failed: $error'),
        );
      } else {
        completer.complete(message['value']);
      }
    });

    engine.onMessage('kelivo', (dynamic value) {
      if (value is! Map) {
        throw const _WorkerFailure('host', 'Malformed host request');
      }
      final id = value['id'];
      final method = value['method'];
      if (id is! int || method is! String) {
        throw const _WorkerFailure('host', 'Malformed host request');
      }
      const hostMethods = {
        'storage.get',
        'storage.set',
        'storage.delete',
        'http.fetch',
      };
      if (!hostMethods.contains(method)) {
        throw _WorkerFailure('host', 'Unsupported host method: $method');
      }
      final completer = Completer<Object?>();
      pending[id] = completer;
      mainPort.send({
        'type': 'hostRequest',
        'replyPort': hostResponses.sendPort,
        'id': id,
        'method': method,
        'arguments': value['arguments'] ?? const {},
      });
      return completer.future;
    });

    _evaluate(engine, _hostBootstrap, failureKind: 'export');
    _evaluate(engine, config['source'] as String, failureKind: 'export');

    final tools = (config['tools'] as List).cast<String>();
    final toolName = config['toolName'] as String?;
    final validationSource =
        '''
(() => {
  const ex = globalThis.exports;
  if (ex === null || (typeof ex !== 'object' && typeof ex !== 'function')) {
    throw new Error('global exports must be an object');
  }
  if (ex.activate !== undefined && typeof ex.activate !== 'function') {
    throw new Error('exports.activate must be a function');
  }
  const names = ${jsonEncode(tools)};
  if (ex.tools !== undefined &&
      (ex.tools === null || typeof ex.tools !== 'object')) {
    throw new Error('exports.tools must be an object');
  }
  const declared = new Set(names);
  if (ex.tools !== undefined) {
    for (const name of Object.keys(ex.tools)) {
      if (!declared.has(name)) {
        throw new Error(
          'Undeclared export exports.tools[' + JSON.stringify(name) + ']',
        );
      }
    }
  }
  for (const name of names) {
    if (typeof (ex.tools || {})[name] !== 'function') {
      throw new Error('Missing export exports.tools[' + JSON.stringify(name) + ']');
    }
  }
  return true;
})()
''';
    _evaluate(engine, validationSource, failureKind: 'export');

    final invocationSource =
        '''
Promise.resolve().then(() => {
  const ex = globalThis.exports;
  const toolName = ${jsonEncode(toolName)};
  const args = ${jsonEncode(config['arguments'])};
  const config = ${jsonEncode(config['config'])};
  if (toolName === null) {
    return ex.activate === undefined ? null : ex.activate(config);
  }
  return ex.tools[toolName](args, config);
})
''';
    final evaluation = _evaluate(engine, invocationSource);
    pump = Timer.periodic(const Duration(milliseconds: 1), (_) {
      engine.executePendingJob();
    });
    final raw = evaluation.rawResult;
    final value = raw is Future ? await raw : raw;
    pump.cancel();
    if (hostCallFailed) {
      throw _WorkerFailure('host', 'Plugin host call failed');
    }
    if (outputExceeded) {
      throw _WorkerFailure(
        'result',
        'Console output exceeds ${config['maxOutputBytes']} bytes',
      );
    }
    final encoded = jsonEncode(value);
    if (utf8.encode(encoded).length > (config['maxResultBytes'] as int)) {
      throw _WorkerFailure(
        'result',
        'Plugin result exceeds ${config['maxResultBytes']} bytes',
      );
    }
    mainPort.send({'type': 'result', 'value': value, 'output': output});
  } on _WorkerFailure catch (error) {
    mainPort.send({
      'type': 'error',
      'kind': error.kind,
      'message': error.message,
    });
  } catch (error) {
    mainPort.send({
      'type': 'error',
      'kind': _nativeFailureKind(error),
      'message': error.toString(),
    });
  } finally {
    pump?.cancel();
    hostResponses.close();
    try {
      runtime?.dispose();
    } catch (_) {
      // Teardown must never replace the already-sent result or error.
    }
  }
}
