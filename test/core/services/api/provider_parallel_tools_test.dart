import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/claude_official.dart';
import 'package:Kelivo/core/services/api/providers/google_common.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';

const _tools = ['read_file', 'list_dir'];

/// The first response asks for both tools in one turn; the second ends it.
Map<String, dynamic> _response(String transport, bool first) {
  if (transport == 'gemini') {
    return {
      'candidates': [
        {
          'content': {
            'role': 'model',
            'parts': [
              if (first)
                for (final name in _tools)
                  {
                    'functionCall': {'name': name, 'args': {}},
                  }
              else
                {'text': 'done'},
            ],
          },
          'finishReason': 'STOP',
        },
      ],
    };
  }
  if (transport == 'claude' || transport == 'vertex') {
    return {
      'id': first ? 'msg-1' : 'msg-2',
      'type': 'message',
      'role': 'assistant',
      'content': [
        if (first)
          for (final name in _tools)
            {'type': 'tool_use', 'id': 'call-$name', 'name': name, 'input': {}}
        else
          {'type': 'text', 'text': 'done'},
      ],
      'stop_reason': first ? 'tool_use' : 'end_turn',
    };
  }
  if (transport == 'responses') {
    return {
      'id': first ? 'resp-1' : 'resp-2',
      'output': [
        if (first)
          for (final name in _tools)
            {
              'id': 'fc-$name',
              'type': 'function_call',
              'call_id': 'call-$name',
              'name': name,
              'arguments': '{}',
            }
        else
          {
            'id': 'm-2',
            'type': 'message',
            'role': 'assistant',
            'content': [
              {'type': 'output_text', 'text': 'done'},
            ],
          },
      ],
    };
  }
  return {
    'choices': [
      {
        'index': 0,
        'message': {
          'role': 'assistant',
          'content': first ? '' : 'done',
          if (first)
            'tool_calls': [
              for (final (index, name) in _tools.indexed)
                {
                  'index': index,
                  'id': 'call-$name',
                  'type': 'function',
                  'function': {'name': name, 'arguments': '{}'},
                },
            ],
        },
        'finish_reason': first ? 'tool_calls' : 'stop',
      },
    ],
  };
}

String _sse(String transport, Map<String, dynamic> body) {
  final events = <Map<String, dynamic>>[];
  if (transport == 'gemini') {
    events.add(body);
  } else if (transport == 'claude' || transport == 'vertex') {
    events.add({
      'type': 'message_start',
      'message': {'id': body['id'], 'type': 'message', 'role': 'assistant'},
    });
    for (final (index, content) in (body['content'] as List).indexed) {
      events.add({
        'type': 'content_block_start',
        'index': index,
        'content_block': content,
      });
      events.add({'type': 'content_block_stop', 'index': index});
    }
    events.add({
      'type': 'message_delta',
      'delta': {'stop_reason': body['stop_reason']},
    });
    events.add({'type': 'message_stop'});
  } else if (transport == 'responses') {
    for (final (index, item) in (body['output'] as List).indexed) {
      events.add({
        'type': 'response.output_item.added',
        'output_index': index,
        'item': item,
      });
      if (item['type'] == 'message') {
        events.add({
          'type': 'response.output_text.delta',
          'output_index': index,
          'item_id': item['id'],
          'delta': 'done',
        });
      }
      events.add({
        'type': 'response.output_item.done',
        'output_index': index,
        'item': item,
      });
    }
    events.add({'type': 'response.completed', 'response': body});
  } else {
    final choice = (body['choices'] as List).single as Map;
    events.add({
      'choices': [
        {'index': 0, 'delta': choice['message']},
      ],
    });
    events.add({
      'choices': [
        {'index': 0, 'delta': {}, 'finish_reason': choice['finish_reason']},
      ],
    });
  }
  return events.map((event) => 'data: ${jsonEncode(event)}\n\n').join();
}

void main() {
  for (final transport in ['chat', 'responses', 'claude', 'vertex', 'gemini']) {
    for (final stream in [false, true]) {
      test(
        '$transport stream=$stream runs look-only tools of one turn together',
        () async {
          final followUps = <String>[];
          var requests = 0;
          final client = MockClient((request) async {
            final first = requests++ == 0;
            if (!first) followUps.add(request.body);
            final body = _response(transport, first);
            return http.Response(
              stream ? _sse(transport, body) : jsonEncode(body),
              200,
              headers: {
                'content-type': stream
                    ? 'text/event-stream'
                    : 'application/json',
              },
            );
          });
          addTearDown(client.close);
          final openai = transport == 'chat' || transport == 'responses';
          final config = ProviderConfig(
            id: 'Test',
            enabled: true,
            name: 'Test',
            apiKey: 'k',
            providerType: openai
                ? ProviderKind.openai
                : transport == 'claude'
                ? ProviderKind.claude
                : ProviderKind.google,
            baseUrl: transport == 'vertex'
                ? 'https://aiplatform.googleapis.com'
                : 'https://example.test',
            vertexAI: transport == 'vertex',
            projectId: 'test-project',
            location: 'global',
            useResponseApi: transport == 'responses',
          );
          final send = openai
              ? sendOpenAIStream
              : transport == 'claude'
              ? sendClaudeStream
              : sendGoogleStream;

          var running = 0;
          var peak = 0;
          final started = <String>[];
          final chunks = await send(
            client,
            config,
            openai
                ? 'gpt-4o'
                : transport == 'gemini'
                ? 'gemini-2.5-flash'
                : 'claude-sonnet-4-5',
            const [
              {'role': 'user', 'content': 'look around'},
            ],
            stream: stream,
            tools: [
              for (final name in _tools)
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
            onToolCall: (name, arguments, {toolCallId}) async {
              started.add(name);
              if (++running > peak) peak = running;
              // The first call takes longer, so the second would overtake it
              // if results were reported as they come in.
              await Future<void>.delayed(
                Duration(milliseconds: name == _tools.first ? 40 : 10),
              );
              running--;
              return 'result of $name';
            },
          ).toList();

          expect(peak, 2);
          expect(started, _tools);
          expect(
            chunks.whereType<ToolCallResult>().map((result) => result.output),
            [for (final name in _tools) 'result of $name'],
          );
          // Each tool ran once, and the model got both results, in order.
          expect(requests, 2);
          final followUp = followUps.single;
          final positions = [
            for (final name in _tools) followUp.indexOf('result of $name'),
          ];
          expect(positions.first, isNonNegative);
          expect(positions.last, greaterThan(positions.first));
        },
      );
    }
  }
}
