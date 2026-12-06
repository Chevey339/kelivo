import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/claude_official.dart';
import 'package:Kelivo/core/services/api/providers/google_common.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';

String _event(Map<String, dynamic> data) => 'data: ${jsonEncode(data)}\n\n';

/// The events of one streamed tool call. [closed] is false for relays that
/// never send a `content_block_stop`.
String _call(String transport, int index, String name, {bool closed = true}) {
  if (transport == 'gemini') {
    return _event({
      'candidates': [
        {
          'content': {
            'role': 'model',
            'parts': [
              {
                'functionCall': {'name': name, 'args': {}},
              },
            ],
          },
        },
      ],
    });
  }
  return [
    _event({
      'type': 'content_block_start',
      'index': index,
      'content_block': {
        'type': 'tool_use',
        'id': 'call-$name',
        'name': name,
        'input': {},
      },
    }),
    if (closed) _event({'type': 'content_block_stop', 'index': index}),
  ].join();
}

String _start(String transport) => transport == 'gemini'
    ? ''
    : _event({
        'type': 'message_start',
        'message': {'id': 'msg-1', 'type': 'message', 'role': 'assistant'},
      });

String _failure(String transport) => transport == 'gemini'
    ? _event({
        'error': {'code': 503, 'message': 'boom', 'status': 'UNAVAILABLE'},
      })
    : 'event: error\n${_event({
        'type': 'error',
        'error': {'type': 'overloaded_error', 'message': 'boom'},
      })}';

/// The protocol's own end of a response that asked for tools.
String _end(String transport) => transport == 'gemini'
    ? _event({
        'candidates': [
          {
            'content': {'role': 'model', 'parts': []},
            'finishReason': 'STOP',
          },
        ],
      })
    : _event({
            'type': 'message_delta',
            'delta': {'stop_reason': 'tool_use'},
          }) +
          _event({'type': 'message_stop'});

/// A complete response that ends the turn with plain text.
String _done(String transport) => transport == 'gemini'
    ? _event({
        'candidates': [
          {
            'content': {
              'role': 'model',
              'parts': [
                {'text': 'done'},
              ],
            },
            'finishReason': 'STOP',
          },
        ],
      })
    : [
        _event({
          'type': 'message_start',
          'message': {'id': 'msg-2', 'type': 'message', 'role': 'assistant'},
        }),
        _event({
          'type': 'content_block_start',
          'index': 0,
          'content_block': {'type': 'text', 'text': ''},
        }),
        _event({
          'type': 'content_block_delta',
          'index': 0,
          'delta': {'type': 'text_delta', 'text': 'done'},
        }),
        _event({'type': 'content_block_stop', 'index': 0}),
        _event({
          'type': 'message_delta',
          'delta': {'stop_reason': 'end_turn'},
        }),
        _event({'type': 'message_stop'}),
      ].join();

/// One streamed request whose body the test writes as it goes; any later
/// request gets [_done].
class _Turn {
  _Turn(this.transport) {
    client = MockClient.streaming((request, _) async {
      final first = requests++ == 0;
      return http.StreamedResponse(
        first ? _body.stream : Stream.value(utf8.encode(_done(transport))),
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });
  }

  final String transport;
  late final MockClient client;
  final _body = StreamController<List<int>>();
  var requests = 0;

  void send(String events) => _body.add(utf8.encode(events));
  Future<void> close() => _body.close();

  Stream<StreamChunk> run(ToolCallHandler onToolCall) {
    final config = ProviderConfig(
      id: 'Test',
      enabled: true,
      name: 'Test',
      apiKey: 'k',
      providerType: transport == 'claude'
          ? ProviderKind.claude
          : ProviderKind.google,
      baseUrl: transport == 'vertex'
          ? 'https://aiplatform.googleapis.com'
          : 'https://example.test',
      vertexAI: transport == 'vertex',
      projectId: 'test-project',
      location: 'global',
    );
    return (transport == 'claude' ? sendClaudeStream : sendGoogleStream)(
      client,
      config,
      transport == 'gemini' ? 'gemini-2.5-flash' : 'claude-sonnet-4-5',
      const [
        {'role': 'user', 'content': 'go'},
      ],
      stream: true,
      tools: [
        for (final name in ['read_file', 'list_dir', 'write_file'])
          {
            'type': 'function',
            'function': {
              'name': name,
              'parameters': {
                'type': 'object',
                'properties': <String, dynamic>{},
              },
            },
          },
      ],
      onToolCall: onToolCall,
    );
  }
}

typedef ToolCallHandler =
    Future<Object?> Function(
      String name,
      Map<String, dynamic> args, {
      String? toolCallId,
    });

void main() {
  for (final transport in ['claude', 'vertex', 'gemini']) {
    test(
      '$transport: a failed reply starts no tool that was waiting',
      () async {
        final turn = _Turn(transport);
        addTearDown(turn.client.close);
        final started = <String>[];
        final readStarted = Completer<void>();
        final finishRead = Completer<String>();
        final done = turn.run((name, _, {toolCallId}) {
          started.add(name);
          if (name != 'read_file') return Future.value('wrote');
          readStarted.complete();
          return finishRead.future;
        }).drain<void>();
        final failed = expectLater(done, throwsA(anything));

        turn.send(
          _start(transport) +
              _call(transport, 0, 'read_file') +
              _call(transport, 1, 'write_file'),
        );
        await readStarted.future.timeout(const Duration(seconds: 3));
        // The read is still running when the server gives up on the reply.
        turn.send(_failure(transport));
        await failed;

        finishRead.complete('read');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        // Nothing would carry the write's result back to the chat.
        expect(started, ['read_file']);
        await turn.close();
      },
    );

    test(
      '$transport: a result is reported without waiting for the server',
      () async {
        final turn = _Turn(transport);
        addTearDown(turn.client.close);
        final result = Completer<Object?>();
        final done = turn
            .run((name, _, {toolCallId}) async => 'result of $name')
            .forEach((chunk) {
              if (chunk case ToolCallResult(:final output)) {
                result.complete(output);
              }
            });
        final failed = expectLater(done, throwsA(anything));

        turn.send(_start(transport) + _call(transport, 0, 'read_file'));
        // The connection stays open and silent after the call.
        expect(
          await result.future.timeout(const Duration(seconds: 3)),
          'result of read_file',
        );
        turn.send(_failure(transport));
        await failed;
        await turn.close();
      },
    );
  }

  for (final transport in ['claude', 'vertex', 'gemini']) {
    // Some servers and relays keep the HTTP response open after the
    // protocol's own end of message.
    test('$transport: a text reply ends at its end marker', () async {
      final turn = _Turn(transport);
      addTearDown(turn.client.close);
      final done = turn.run((_, _, {toolCallId}) async => '').toList();
      turn.send(_done(transport));
      final chunks = await done.timeout(const Duration(seconds: 3));
      expect(
        chunks.whereType<TextDelta>().map((chunk) => chunk.text).join(),
        'done',
      );
      expect(turn.requests, 1);
      await turn.close();
    });
  }

  // Gemini is left out: with function calls in a reply its decoder reads on
  // until the server closes the stream, as it always has.
  for (final transport in ['claude', 'vertex']) {
    test('$transport: a reply with tools ends at its end marker', () async {
      final turn = _Turn(transport);
      addTearDown(turn.client.close);
      final done = turn
          .run((name, _, {toolCallId}) async => 'result of $name')
          .toList();
      turn.send(
        _start(transport) + _call(transport, 0, 'read_file') + _end(transport),
      );
      final chunks = await done.timeout(const Duration(seconds: 3));
      expect(
        chunks.whereType<ToolCallResult>().single.output,
        'result of read_file',
      );
      expect(turn.requests, 2);
      await turn.close();
    });
  }

  for (final transport in ['claude', 'vertex']) {
    test('$transport: calls a relay never closes run like any other', () async {
      final turn = _Turn(transport);
      addTearDown(turn.client.close);
      var running = 0;
      var peak = 0;
      final started = <String>[];
      final chunks = turn.run((name, _, {toolCallId}) async {
        started.add(name);
        if (++running > peak) peak = running;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        running--;
        return 'result of $name';
      }).toList();

      turn.send(
        _start(transport) +
            _call(transport, 0, 'read_file', closed: false) +
            _call(transport, 1, 'list_dir', closed: false) +
            _event({
              'type': 'message_delta',
              'delta': {'stop_reason': 'tool_use'},
            }) +
            _event({'type': 'message_stop'}),
      );
      await turn.close();

      expect((await chunks).whereType<ToolCallResult>().map((r) => r.output), [
        'result of read_file',
        'result of list_dir',
      ]);
      expect(started, ['read_file', 'list_dir']);
      expect(peak, 2);
      expect(turn.requests, 2);
    });
  }
}
