import 'dart:convert';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_request_shaping.dart';
import 'package:Kelivo/core/services/api/request_token_estimate.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Responses cache writes use one reported total or the TTL buckets', () {
    const buckets = {'ttl_30m_tokens': 10, 'ttl_12h_tokens': 13};
    for (final total in [null, 0, 42]) {
      for (final nested in [true, false]) {
        final usage = tokenUsageFromOpenAICompatible({
          'input_tokens': 100,
          'output_tokens': 5,
          'input_tokens_details': {
            'cached_tokens': 20,
            if (total != null) 'cache_write_tokens': total,
            if (nested) 'cache_write_tokens_details': buckets,
          },
          'cache_write_tokens_details': nested
              ? {'ttl_30m_tokens': 100}
              : buckets,
        });
        expect(usage.cacheWriteTokens, total ?? 23);
        expect(usage.cachedTokens, 20);
        expect(usage.totalTokens, 105);
      }
    }
  });
  for (final responses in [false, true]) {
    test(
      'missing streaming usage counts the posted input and UTF-8 output, responses=$responses',
      () async {
        late int input;
        final client = MockClient((request) async {
          input = estimateRequestInput(
            jsonDecode(request.body) as Map<String, dynamic>,
            ProviderKind.openai,
          );
          final events = responses
              ? [
                  {'type': 'response.output_text.delta', 'delta': '你好hello'},
                  {
                    'type': 'response.completed',
                    'response': {'status': 'completed'},
                  },
                ]
              : [
                  {
                    'choices': [
                      {
                        'delta': {'content': '你好hello'},
                      },
                    ],
                  },
                ];
          return _sse(events);
        });
        addTearDown(client.close);
        final chunks = await sendOpenAIStream(
          client,
          ProviderConfig(
            id: 'test',
            enabled: true,
            name: 'test',
            apiKey: 'test',
            baseUrl: 'https://example.test/v1',
            providerType: ProviderKind.openai,
            useResponseApi: responses,
          ),
          'test',
          [
            {'role': 'user', 'content': 'a short prompt'},
          ],
        ).toList();
        final usage = chunks.whereType<Usage>().last;
        expect(usage.estimated, isTrue);
        expect(usage.usage.totalTokens, input + 3);
      },
    );
  }

  for (final stream in [true, false]) {
    for (final responses in [true, false]) {
      for (final reported in [true, false]) {
        test(
          'final tool request uses its own input and output '
          '(stream=$stream, responses=$responses, reported=$reported)',
          () async {
            final inputs = <int>[];
            final client = MockClient((request) async {
              inputs.add(
                estimateRequestInput(
                  jsonDecode(request.body) as Map<String, dynamic>,
                  ProviderKind.openai,
                ),
              );
              return _toolRound(
                responses: responses,
                stream: stream,
                first: inputs.length == 1,
                reported: reported,
              );
            });
            addTearDown(client.close);
            final chunks = await sendOpenAIStream(
              client,
              ProviderConfig(
                id: 'test',
                enabled: true,
                name: 'test',
                apiKey: 'test',
                baseUrl: 'https://example.test/v1',
                providerType: ProviderKind.openai,
                useResponseApi: responses,
              ),
              'test',
              [
                {'role': 'user', 'content': 'Read the file'},
              ],
              stream: stream,
              tools: [
                {
                  'type': 'function',
                  'function': {
                    'name': 'read_text',
                    'parameters': {'type': 'object', 'properties': {}},
                  },
                },
              ],
              onToolCall: (name, args, {toolCallId}) async => '正文' * 4000,
            ).toList();
            expect(inputs, hasLength(2));
            expect(inputs.last, greaterThan(5000));
            final usage = chunks.whereType<Usage>().last;
            expect(usage.usage.totalTokens, reported ? 82 : inputs.last + 3);
            expect(usage.estimated, !reported);
          },
        );
      }
    }
  }

  test('chat completions usage maps reasoning and cached tokens', () {
    final usage = tokenUsageFromOpenAICompatible({
      'prompt_tokens': 40,
      'completion_tokens': 12,
      'prompt_tokens_details': {'cached_tokens': 6},
      'completion_tokens_details': {'reasoning_tokens': 5},
    });

    expect(usage.promptTokens, 40);
    expect(usage.completionTokens, 12);
    expect(usage.cachedTokens, 6);
    expect(usage.reasoningTokens, 5);
    expect(usage.cacheWriteTokens, 0);
    expect(usage.totalTokens, 52);
  });

  test('responses usage maps reasoning and cached tokens', () {
    final usage = tokenUsageFromOpenAICompatible({
      'input_tokens': 80,
      'output_tokens': 20,
      'input_tokens_details': {'cached_tokens': 11},
      'output_tokens_details': {'reasoning_tokens': 9},
    });

    expect(usage.promptTokens, 80);
    expect(usage.completionTokens, 20);
    expect(usage.cachedTokens, 11);
    expect(usage.reasoningTokens, 9);
    expect(usage.cacheWriteTokens, 0);
    expect(usage.totalTokens, 100);
  });
}

http.Response _sse(List<Map<String, dynamic>> events) => http.Response.bytes(
  utf8.encode(
    [
      for (final event in events) 'data: ${jsonEncode(event)}\n\n',
      'data: [DONE]\n\n',
    ].join(),
  ),
  200,
  headers: {'content-type': 'text/event-stream'},
);

http.Response _toolRound({
  required bool responses,
  required bool stream,
  required bool first,
  required bool reported,
}) {
  const name = 'read_text';
  const text = '你好hello';
  late final Map<String, dynamic> body;
  if (responses) {
    const call = {
      'type': 'function_call',
      'id': 'fc_1',
      'call_id': 'call_1',
      'name': name,
      'arguments': '{}',
    };
    body = {
      'status': 'completed',
      'output': [
        if (first)
          call
        else
          {
            'type': 'message',
            'content': [
              {'type': 'output_text', 'text': text},
            ],
          },
      ],
      if (first || reported)
        'usage': {
          'input_tokens': first ? 7 : 77,
          'output_tokens': first ? 2 : 5,
        },
    };
    if (stream) {
      return _sse([
        if (first)
          {'type': 'response.output_item.done', 'output_index': 0, 'item': call}
        else
          {'type': 'response.output_text.delta', 'delta': text},
        {'type': 'response.completed', 'response': body},
      ]);
    }
  } else {
    const call = {
      'index': 0,
      'id': 'call_1',
      'type': 'function',
      'function': {'name': name, 'arguments': '{}'},
    };
    body = {
      'choices': [
        {
          (stream ? 'delta' : 'message'): first
              ? {
                  'tool_calls': [call],
                }
              : {'content': text},
          'finish_reason': first ? 'tool_calls' : 'stop',
        },
      ],
      if (first || reported)
        'usage': {
          'prompt_tokens': first ? 7 : 77,
          'completion_tokens': first ? 2 : 5,
        },
    };
    if (stream) return _sse([body]);
  }
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: {'content-type': 'application/json'},
  );
}
