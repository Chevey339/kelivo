import 'dart:async';
import 'dart:isolate';

import '../font/math_font.dart';
import '../options.dart';
import '../parser/parser.dart';
import 'engine.dart';
import 'options.dart';
import 'transfer.dart';

SendPort? _worker;
Future<SendPort>? _starting;
ReceivePort? _replies;
Isolate? _isolate;
var _next = 0;
final Map<int, Completer<MathLayout>> _pending = {};

Future<SendPort> _start() async {
  final ready = Completer<SendPort>();
  final replies = ReceivePort();
  _replies = replies;
  replies.listen((message) {
    if (message is SendPort) {
      ready.complete(message);
      return;
    }
    final [id as int, data] = message as List<Object?>;
    final completer = _pending.remove(id);
    if (completer == null) return;
    if (data is List<Object?>) {
      completer.complete(decodeLayout(data, [MathFont.latinModern]));
    } else {
      completer.completeError(StateError('$data'));
    }
  });
  _isolate = await Isolate.spawn(_serve, replies.sendPort);
  return _worker = await ready.future;
}

void _serve(SendPort main) {
  final requests = ReceivePort();
  main.send(requests.sendPort);
  requests.listen((message) {
    final [id, source, parse, layout] = message as List<Object?>;
    try {
      final result = layoutFormula(
        LatexParser(source! as String, options: parse! as ParseOptions).parse(),
        options: layout! as LayoutOptions,
        font: MathFont.latinModern,
      );
      main.send([id, encodeLayout(result)]);
    } on Object catch (e) {
      main.send([id, '$e']);
    }
  });
}

/// Sends the job to the worker isolate, starting it on first use.
Future<MathLayout> layoutInBackground(
  String source,
  ParseOptions parseOptions,
  LayoutOptions layoutOptions,
) async {
  final worker = _worker ?? await (_starting ??= _start());
  final id = _next++;
  final completer = _pending[id] = Completer<MathLayout>();
  worker.send([id, source, parseOptions, layoutOptions]);
  return completer.future;
}

/// Stops the worker; pending requests fail.
void stopBackgroundLayout() {
  _isolate?.kill();
  _replies?.close();
  _isolate = null;
  _replies = null;
  _worker = null;
  _starting = null;
  for (final c in _pending.values) {
    c.completeError(StateError('background layout stopped'));
  }
  _pending.clear();
}
