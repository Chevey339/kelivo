import 'dart:async';
import 'dart:convert';

import 'package:Kelivo/core/models/auto_retry_options.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart'
    show ToolCallHandler;
import 'package:Kelivo/core/services/api/response_incomplete_exception.dart';
import 'package:Kelivo/core/services/api/retry_policy.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _cut = '{"path":"unfinished';
const _good = '{"path":"a"}';

String _reply(bool responses, bool stream, int round, List<String?> args) {
  final calls = [
    for (final raw in args)
      {'name': 'lookup', if (raw != null) 'arguments': raw},
  ];
  final frames = <Map>[];
  final Map body;
  if (responses) {
    final output = [
      for (final (i, call) in calls.indexed)
        {
          'type': 'function_call',
          'call_id': 'c$round-$i',
          'status': 'completed',
          ...call,
        },
    ];
    body = {'status': 'completed', 'output': output};
    for (final (i, item) in output.indexed) {
      frames.add({
        'type': 'response.output_item.done',
        'output_index': i,
        'item': item,
      });
    }
    frames.add({'type': 'response.completed', 'response': body});
  } else {
    body = {
      'choices': [
        {
          stream ? 'delta' : 'message': {
            'role': 'assistant',
            'content': calls.isEmpty ? 'done' : 'looking',
            if (calls.isNotEmpty)
              'tool_calls': [
                for (final (i, call) in calls.indexed)
                  {
                    'id': 'c$round-$i',
                    'type': 'function',
                    'index': i,
                    'function': call,
                  },
              ],
          },
          'finish_reason': args.contains(_cut)
              ? 'length'
              : calls.isEmpty
              ? 'stop'
              : 'tool_calls',
        },
      ],
    };
    frames.add(body);
  }
  return stream
      ? '${frames.map((frame) => 'data: ${jsonEncode(frame)}\n\n').join()}data: [DONE]\n\n'
      : jsonEncode(body);
}

void main() {
  for (final responses in [false, true]) {
    Stream<StreamChunk> send(
      http.Client client, {
      required bool stream,
      required ToolCallHandler onToolCall,
    }) => sendOpenAIStream(
      client,
      ProviderConfig(
        id: 'test',
        enabled: true,
        name: 'Test',
        apiKey: 'k',
        baseUrl: 'https://example.test',
        providerType: ProviderKind.openai,
        useResponseApi: responses,
      ),
      'gpt-4o',
      const [
        {'role': 'user', 'content': 'go'},
      ],
      tools: const [
        {
          'type': 'function',
          'function': {
            'name': 'lookup',
            'parameters': {'type': 'object', 'properties': {}},
          },
        },
      ],
      stream: stream,
      onToolCall: onToolCall,
    );

    final api = responses ? 'Responses' : 'Chat';
    test('$api stops a flood while the SSE connection is still open', () async {
      final source = StreamController<List<int>>();
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          source.stream,
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
      );
      addTearDown(client.close);
      addTearDown(source.close);
      var runs = 0;
      final done = send(
        client,
        stream: true,
        onToolCall: (_, _, {toolCallId}) async {
          runs++;
          return 'unexpected';
        },
      ).drain<void>();
      final stopped = expectLater(
        done.timeout(const Duration(seconds: 3)),
        throwsA(isA<ToolCallInterruption>()),
      );
      for (var i = 0; i < 16; i++) {
        final call = {'name': 'lookup', 'arguments': '{}'};
        final frame = responses
            ? {
                'type': 'response.output_item.done',
                'output_index': i,
                'item': {'type': 'function_call', 'call_id': 'c$i', ...call},
              }
            : {
                'choices': [
                  {
                    'delta': {
                      'tool_calls': [
                        {'index': i, 'id': 'c$i', 'function': call},
                      ],
                    },
                  },
                ],
              };
        source.add(utf8.encode('data: ${jsonEncode(frame)}\n\n'));
      }
      await stopped;
      expect(runs, 0);
    });

    for (final stream in [false, true]) {
      group('$api stream=$stream', () {
        void check(
          String label,
          List<List<String?>> rounds, {
          bool blocked = true,
        }) {
          test(label, () async {
            final sent = <Map>[];
            final started = <String>[];
            final results = <String>[];
            final client = MockClient((request) async {
              final i = sent.length;
              sent.add(jsonDecode(request.body));
              return http.Response(
                _reply(
                  responses,
                  stream,
                  i,
                  i < rounds.length ? rounds[i] : [],
                ),
                200,
                headers: {
                  'content-type': stream
                      ? 'text/event-stream'
                      : 'application/json',
                },
              );
            });
            addTearDown(client.close);
            final errors = <Object>[];
            await send(
              client,
              stream: stream,
              onToolCall: (name, args, {toolCallId}) async {
                started.add(toolCallId!);
                return 'ok';
              },
            ).handleError((Object e) => errors.add(e)).forEach((chunk) {
              if (chunk is ToolCallResult) results.add(chunk.id);
            });
            final completed = rounds.length - (blocked ? 1 : 0);
            expect(started, [
              for (var i = 0; i < completed; i++)
                for (var j = 0; j < rounds[i].length; j++) 'c$i-$j',
            ]);
            expect(sent, hasLength(completed + 1));
            if (blocked) {
              expect(errors.single, isA<ResponseIncompleteException>());
              expect(
                shouldRetryError(
                  errors.single,
                  const AutoRetryOptions.defaults(),
                ),
                isFalse,
              );
            } else {
              expect(errors, isEmpty);
            }
            expect(results, started);
          });
        }

        check('cut after a good call', [
          [_good, _cut],
        ]);
        check('cut on followup', [
          ['{}'],
          [_cut],
        ]);
        check('non-object', [
          ['[]'],
        ]);
        check('missing arguments', [
          [null],
        ]);
        final repeated = List.filled(16, '{}');
        check('repeated', [repeated]);
        check('repetition on followup', [
          [_good],
          repeated,
        ]);
        final valid = List.filled(10, '{}');
        check('new response resets the count', [valid, valid], blocked: false);
      });
    }
  }
}
