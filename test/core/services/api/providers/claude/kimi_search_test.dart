import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/services/api/providers/claude/claude_history.dart';
import 'package:Kelivo/core/services/api/providers/claude_official.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';

import '../../../../../support/claude_test_api.dart';

const _status = 'Search results for query:';
const _call = {
  'type': 'server_tool_use',
  'id': 'tool_1',
  'name': 'web_search',
  'input': <String, dynamic>{},
};
const _result = {
  'type': 'web_search_tool_result',
  'tool_use_id': 'srvtoolu_1',
  'content': [],
};
const _answer = {'type': 'text', 'text': 'Answer'};

String _stream(List<Map<String, dynamic>> blocks) => sseRound('kimi', [
  for (final (i, block) in blocks.indexed) ...[
    {
      'type': 'content_block_start',
      'index': i,
      'content_block': {...block, if (block['type'] == 'text') 'text': ''},
    },
    if (block['text'] case final String text)
      for (final part in [text.substring(0, 1), text.substring(1)])
        {
          'type': 'content_block_delta',
          'index': i,
          'delta': {'type': 'text_delta', 'text': part},
        },
    {'type': 'content_block_stop', 'index': i},
  ],
  {'type': 'message_stop'},
]);

Future<List<StreamChunk>> _send(
  List<Map<String, dynamic>> blocks, {
  required bool stream,
  String? baseUrl,
}) {
  final client = MockClient(
    (request) async => http.Response(
      stream ? _stream(blocks) : jsonEncode({'content': blocks}),
      200,
      headers: {
        'content-type': stream ? 'text/event-stream' : 'application/json',
      },
    ),
  );
  addTearDown(client.close);
  return sendClaudeStream(
    client,
    claudeConfig(
      baseUrl: baseUrl ?? OAuthProvider.kimi.baseUrl,
      modelOverrides: const {
        'k3': {
          'builtInTools': ['search'],
        },
      },
    ),
    'k3',
    const [
      {'role': 'user', 'content': 'Hi'},
    ],
    stream: stream,
  ).toList();
}

String _text(List<StreamChunk> chunks) =>
    chunks.whereType<TextDelta>().map((d) => d.text).join();

void main() {
  for (final stream in [true, false]) {
    group('Kimi Code Messages (stream=$stream)', () {
      test('empty hosted search contributes no text or tool card', () async {
        final chunks = await _send(const [
          {'type': 'text', 'text': _status},
          _call,
          _result,
          _answer,
        ], stream: stream);
        expect(_text(chunks), 'Answer');
        expect(chunks.whereType<ServerToolStart>(), isEmpty);
        expect(chunks.whereType<ServerToolEnd>(), isEmpty);
        final turn = chunks.whereType<ProviderArtifact>().single;
        expect(turn.kind, claudeTurnArtifactKind);
        expect(turn.payload, isNot(contains(_status)));
      });

      test(
        'keeps the query and matches a result with a different id',
        () async {
          final chunks = await _send([
            {'type': 'text', 'text': _status},
            {
              ..._call,
              'input': {'query': 'weather'},
            },
            {
              ..._result,
              'content': [
                {
                  'type': 'web_search_result',
                  'title': 'Weather',
                  'url': 'https://example.org',
                },
              ],
            },
            _answer,
          ], stream: stream);
          expect(_text(chunks), 'Answer');
          expect(chunks.whereType<ServerToolStart>().single.id, 'tool_1');
          final end = chunks.whereType<ServerToolEnd>().single;
          expect(end.id, 'tool_1');
          expect(end.input, {'query': 'weather'});
          expect((end.output as Map)['items'], hasLength(1));
        },
      );

      test('a query supplied only in the status survives', () async {
        final chunks = await _send(const [
          {'type': 'text', 'text': '$_status weather'},
          _call,
          _result,
          _answer,
        ], stream: stream);
        expect(_text(chunks), 'Answer');
        expect(chunks.whereType<ServerToolEnd>().single.input, {
          'query': 'weather',
        });
      });

      test('unpaired and multiline text remains ordinary text', () async {
        final chunks = await _send(const [
          {'type': 'text', 'text': '$_status\nExample'},
          _call,
          _result,
          _answer,
          {'type': 'text', 'text': _status},
        ], stream: stream);
        expect(_text(chunks), '$_status\nExampleAnswer$_status');
      });

      test('other Messages endpoints preserve their text', () async {
        final chunks = await _send(
          [
            {'type': 'text', 'text': _status},
            _call,
            {..._result, 'tool_use_id': 'tool_1'},
          ],
          stream: stream,
          baseUrl: relayBaseUrl,
        );
        expect(_text(chunks), _status);
        expect(chunks.whereType<ServerToolStart>(), hasLength(1));
      });
    });
  }

  for (final marker in [_status, '$_status weather']) {
    test(
      'only an empty search placeholder is omitted from history ($marker)',
      () async {
        late Map body;
        final client = MockClient((request) async {
          body = jsonDecode(request.body);
          return http.Response('{"content":[]}', 200);
        });
        addTearDown(client.close);
        const ids = ['tool_1', 'srvtoolu_1'];
        await sendClaudeStream(
          client,
          claudeConfig(baseUrl: OAuthProvider.kimi.baseUrl),
          'k3',
          [
            // Earlier rounds can reuse the same tool id. A dropped search
            // must not leave a second result answering this earlier call.
            {'role': 'user', 'content': 'First'},
            {
              'role': 'assistant',
              'tool_calls': [card('tool_1', 'lookup')],
            },
            toolResult('tool_1', 'lookup', 'found'),
            {'role': 'user', 'content': 'Hi'},
            storedTurn(
              [
                [
                  {'type': 'text', 'text': marker},
                  _call,
                  _result,
                  _answer,
                ],
              ],
              [
                for (final id in ids)
                  {
                    ...card(id, 'search_web'),
                    if (id == 'srvtoolu_1')
                      'function': {
                        'name': 'search_web',
                        'arguments': '{"query":" "}',
                      },
                    'metadata': {'server': true},
                  },
              ],
            ),
            for (final id in ids) toolResult(id, 'search_web', '{items: []}'),
            {'role': 'assistant', 'content': '${marker}Answer'},
            {'role': 'user', 'content': 'Next'},
          ],
          stream: false,
        ).toList();
        expect(body['tools'], isNull);
        if (marker != _status) {
          expect(jsonEncode(body['messages']), contains('weather'));
          return;
        }
        final sent = body['messages'] as List;
        expect(jsonEncode(sent[2]), contains('found'));
        expect(sent.skip(3), [
          {'role': 'user', 'content': 'Hi'},
          {
            'role': 'assistant',
            'content': [_answer],
          },
          {'role': 'user', 'content': 'Next'},
        ]);
      },
    );
  }
}
