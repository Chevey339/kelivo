import 'dart:convert';

import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/services/api/reasoning/reasoning_dialects.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/providers/openai/openai_provider.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _grok = ProviderConfig(
  id: 'account',
  name: 'Grok',
  enabled: true,
  apiKey: 'test',
  baseUrl: OAuthProvider.grok.baseUrl,
  providerType: ProviderKind.openai,
  useResponseApi: true,
);
const _schema = {
  'type': 'object',
  'properties': {
    'paths': {'type': 'string'},
    'scopes': {'type': 'string'},
    'nested': {
      'anyOf': [
        {'type': 'string'},
        {'type': 'integer'},
      ],
    },
  },
  'anyOf': [
    {
      'required': ['paths'],
    },
    {
      'required': ['scopes'],
    },
  ],
};
const _tools = [
  {
    'type': 'function',
    'function': {'name': 'lookup', 'parameters': _schema},
  },
];
Map<String, dynamic> _call(String id) => {
  'type': 'function_call',
  'call_id': id,
  'name': 'lookup',
  'arguments': jsonEncode({'paths': id}),
  'status': 'completed',
};
http.Response _events(List<Map> output, {bool streamFirst = false}) {
  final events = [
    if (streamFirst)
      {
        'type': 'response.output_item.done',
        'output_index': 0,
        'item': output.first,
      },
    {
      'type': 'response.completed',
      'response': {'status': 'completed', 'output': output},
    },
  ];
  return http.Response(
    events.map((event) => 'data: ${jsonEncode(event)}\n\n').join(),
    200,
  );
}

void main() {
  test(
    'SuperGrok recovers declared terminal calls once on initial and tool rounds',
    () async {
      final bodies = <Map>[];
      final client = MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map);
        return switch (bodies.length) {
          1 => _events([
            _call('a'),
            _call('b'),
            _call('a'),
            _call(' a '),
          ], streamFirst: true),
          2 => _events([
            _call('c'),
            {..._call('d'), 'status': 'incomplete'},
            {..._call('e'), 'arguments': '{'},
            {..._call('f'), 'name': 'undeclared'},
          ]),
          _ => _events([]),
        };
      });
      addTearDown(client.close);
      final calls = <String>[];
      final chunks = await sendOpenAIStream(
        client,
        _grok.copyWith(oauthProvider: OAuthProvider.grok),
        'grok-4.7',
        [
          {'role': 'user', 'content': 'go'},
        ],
        tools: _tools,
        onToolCall: (name, args, {toolCallId}) async {
          expect(name, 'lookup');
          expect(toolCallId, args['paths']);
          calls.add(toolCallId!);
          return 'ok';
        },
      ).toList();
      expect(calls, ['a', 'b', 'c']);
      expect(chunks.whereType<ToolCallStart>().map((c) => c.id), calls);
      expect(chunks.whereType<ToolCallEnd>().map((c) => c.id), calls);
      expect(bodies, hasLength(3));
      for (final body in bodies) {
        final params = body['tools'].single['parameters'] as Map;
        expect(params, isNot(contains('anyOf')));
        expect(params['properties'], _schema['properties']);
      }
      final input = (bodies.last['input'] as List).cast<Map>();
      for (final type in ['function_call', 'function_call_output']) {
        expect(
          input
              .where((item) => item['type'] == type)
              .map((item) => item['call_id']),
          calls,
        );
      }
    },
  );

  test(
    'terminal-only recovery excludes API keys, forced tool_choice none and proxies',
    () async {
      final client = MockClient((request) async => _events([_call('a')]));
      addTearDown(client.close);
      for (final config in [
        _grok,
        _grok.copyWith(oauthProvider: OAuthProvider.grok),
        _grok.copyWith(baseUrl: 'https://proxy.test/v1'),
      ]) {
        await sendOpenAIStream(
          client,
          config,
          'grok-4.7',
          [
            {'role': 'user', 'content': 'go'},
          ],
          tools: _tools,
          extraBody: config.isOAuth ? {'tool_choice': 'none'} : null,
          onToolCall: (name, args, {toolCallId}) async =>
              fail('unadvertised call'),
        ).drain<void>();
      }
    },
  );

  test(
    'only xAI simplifies root required fragments and keeps typed unions intact',
    () async {
      const typed = {
        'type': 'object',
        'oneOf': [
          {
            'type': 'object',
            'properties': {
              'key': {'type': 'string'},
            },
          },
        ],
      };
      final typeless = Map.of(_schema)..remove('type');
      final tools = [
        ..._tools,
        {
          'type': 'function',
          'function': {'name': 'typeless', 'parameters': typeless},
        },
        {
          'type': 'function',
          'function': {'name': 'typed', 'parameters': typed},
        },
      ];
      final before = jsonEncode(tools);
      for (final cfg in [
        _grok,
        _grok.copyWith(baseUrl: 'https://relay.example/v1'),
      ]) {
        final client = MockClient((request) async {
          final sent = jsonDecode(request.body)['tools'] as List;
          expect(sent.last['parameters'], typed);
          if (cfg == _grok) {
            expect(sent.first['parameters'], isNot(contains('anyOf')));
            expect(sent[1]['parameters'], sent.first['parameters']);
            expect(sent[1]['description'], contains('required'));
          } else {
            expect(sent.first['parameters'], _schema);
            expect(sent[1]['parameters'], typeless);
          }
          return _events([]);
        });
        addTearDown(client.close);
        await sendOpenAIStream(client, cfg, 'grok-4.7', [
          {'role': 'user', 'content': 'go'},
        ], tools: tools).drain<void>();
      }
      expect(jsonEncode(tools), before);
    },
  );

  test(
    'fixed Grok reasoning ignores stale levels without losing reasoning replay',
    () async {
      final cfg = _grok.copyWith(
        modelOverrides: {
          'alias': {
            'apiModelId': 'grok-4.20-0309-reasoning',
            'reasoning': {
              'dialect': 'openaiResponsesReasoning',
              'levels': ['low', 'high'],
              'canDisable': true,
            },
          },
        },
      );
      final bodies = <Map>[];
      final client = MockClient((request) async {
        bodies.add(jsonDecode(request.body) as Map);
        return _events([]);
      });
      addTearDown(client.close);
      for (final id in [
        'alias',
        'grok-4.1-fast-reasoning',
        'grok-4.20-0309-reasoning',
      ]) {
        final spec = ModelSpecResolver.instance.spec(cfg, id);
        expect(spec.reasoning.levels, isEmpty);
        expect(spec.reasoning.replay, ReasoningReplayPolicy.all);
        for (final request in [
          ReasoningRequest.off,
          const ReasoningRequest(ReasoningLevel.high),
        ]) {
          expect(
            resolveReasoning(spec, request).effective,
            ReasoningLevel.auto,
          );
          await sendOpenAIStream(client, cfg, id, [
            {'role': 'user', 'content': 'go'},
          ], reasoning: request).drain<void>();
          expect(bodies.last, isNot(contains('reasoning')));
        }
      }
      for (final id in ['grok-4.20-multi-agent-0309', 'grok-4.7-build-fast']) {
        await sendOpenAIStream(
          client,
          cfg,
          id,
          [
            {'role': 'user', 'content': 'go'},
          ],
          reasoning: const ReasoningRequest(ReasoningLevel.high),
        ).drain<void>();
        expect(bodies.last['reasoning']['effort'], 'high');
      }
    },
  );
}
