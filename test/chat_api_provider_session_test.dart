import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/models/auto_retry_options.dart';
import 'package:Kelivo/core/providers/model_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/api/chat_api_helpers.dart'
    show customHeaders;
import 'package:Kelivo/core/services/api/chat_api_service.dart';
import 'package:Kelivo/core/services/api/provider_request_headers.dart';
import 'package:Kelivo/core/services/api/stream/stream_chunk.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Keep the actual endpoint until the transport opens the connection.
class _Loopback extends HttpOverrides {
  _Loopback(this.port);
  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) => _LocalClient(
    super.createHttpClient(context)..findProxy = (_) => 'DIRECT',
    port,
  );
}

class _LocalClient implements HttpClient {
  _LocalClient(this.inner, this.port);
  final HttpClient inner;
  final int port;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => inner.openUrl(
    method,
    url.replace(scheme: 'http', host: '127.0.0.1', port: port),
  );

  @override
  set connectionTimeout(Duration? value) => inner.connectionTimeout = value;
  @override
  set idleTimeout(Duration value) => inner.idleTimeout = value;
  @override
  void close({bool force = false}) => inner.close(force: force);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _openCode = 'https://opencode.ai/zen/go/v1';
const _commandCode = 'https://api.commandcode.ai/provider/v1';
const _commandHeader = 'CommandCode-Session-Id';

ProviderConfig _config({
  required String baseUrl,
  ProviderKind kind = ProviderKind.openai,
  bool responses = false,
}) => ProviderConfig(
  id: 'Custom',
  name: 'Custom',
  enabled: true,
  apiKey: 'test-key',
  baseUrl: baseUrl,
  providerType: kind,
  useResponseApi: responses,
);

const _reply = {
  'data': [
    {
      'id': 'test-model',
      'index': 0,
      'embedding': [0.1],
    },
  ],
  'choices': [
    {
      'message': {'role': 'assistant', 'content': 'ok'},
      'finish_reason': 'stop',
    },
  ],
  'content': [
    {'type': 'text', 'text': 'ok'},
  ],
  'output': [
    {
      'type': 'message',
      'role': 'assistant',
      'content': [
        {'type': 'output_text', 'text': 'ok'},
      ],
    },
  ],
};

Future<List<({String path, HttpHeaders headers})>> _captureRequests(
  Future<void> Function() send, {
  bool requireSession = false,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  final requests = <({String path, HttpHeaders headers})>[];
  server.listen((request) async {
    requests.add((path: request.uri.path, headers: request.headers));
    await request.drain<void>();
    request.response.headers.contentType = ContentType.json;
    if (requireSession && (request.headers.value('session_id') ?? '').isEmpty) {
      request.response.statusCode = 400;
    }
    request.response.write(jsonEncode(_reply));
    await request.response.close();
  });
  await HttpOverrides.runZoned(
    send,
    createHttpClient: _Loopback(server.port).createHttpClient,
  );
  return requests;
}

void main() {
  test('provider session name wins over stale model and assistant headers', () {
    final cfg = ProviderConfig.fromJson(
      _config(baseUrl: 'https://example.com/v1')
          .copyWith(
            conversationIdHeader: 'CommandCode-Session-Id',
            modelOverrides: {
              'm': {
                'headers': [
                  {'name': 'commandcode-session-id', 'value': 'stale'},
                ],
              },
            },
          )
          .toJson(),
    );
    for (final id in ['one', 'two']) {
      final extra = providerSessionHeaders(
        cfg,
        conversationId: id,
        extraHeaders: const {'x-conversation-id': 'old', 'X-Test': 'keep'},
      );
      expect(customHeaders(cfg, 'm', assistantHeaders: extra), {
        'X-Test': 'keep',
        'CommandCode-Session-Id': id,
      });
    }
    expect(providerSessionHeaders(cfg), isNull);
    expect(
      cfg.copyWith(conversationIdHeader: '').conversationIdHeader,
      isEmpty,
    );
  });

  test('imported IDs retain significant whitespace in the stable mapping', () {
    final cfg = _config(
      baseUrl: 'https://example.com/v1',
    ).copyWith(conversationIdHeader: 'session_id');
    String mapped(String id) =>
        providerSessionHeaders(cfg, conversationId: id)!['X-Conversation-Id']!;
    for (final id in ['chat-a', '中文']) {
      expect(mapped('$id '), isNot(mapped(id)));
      expect(mapped('$id '), mapped('$id '));
      expect(mapped('$id '), hasLength(36));
    }
  });

  test(
    'text connection probes satisfy a mandatory session header gateway',
    () async {
      SharedPreferences.setMockInitialValues({});
      final requests = await _captureRequests(() async {
        for (final route in [
          (kind: ProviderKind.openai, responses: false),
          (kind: ProviderKind.openai, responses: true),
          (kind: ProviderKind.claude, responses: false),
        ]) {
          final cfg =
              _config(
                baseUrl: 'https://example.com/v1',
                kind: route.kind,
                responses: route.responses,
              ).copyWith(
                conversationIdHeader: 'session_id',
                customHeaders: [
                  {'name': 'SESSION_ID', 'value': 'fixed'},
                ],
                modelOverrides: {
                  'test-model': {
                    'headers': [
                      {'name': 'Session_Id', 'value': 'stale'},
                    ],
                  },
                },
              );
          for (var i = 0; i < 2; i++) {
            await ProviderManager.testConnection(cfg, 'test-model');
          }
        }
      }, requireSession: true);
      final ids = requests.map((r) => r.headers.value('session_id')).toSet();
      expect(ids, hasLength(6));
      expect(ids, everyElement(hasLength(36)));
    },
  );

  test('invalid or reserved names leave the standard header intact', () {
    for (final name in ['Authorization', 'Host', 'bad name', 'x\r\nInjected']) {
      final cfg = _config(
        baseUrl: _openCode,
      ).copyWith(conversationIdHeader: name);
      expect(
        customHeaders(
          cfg,
          'm',
          assistantHeaders: const {'X-Conversation-Id': 'chat'},
        ),
        {'X-Conversation-Id': 'chat'},
      );
    }
  });

  test('custom conversation headers coexist with official sessions', () async {
    final requests = await _captureRequests(() async {
      for (final url in ['https://example.com/v1', _openCode, _commandCode]) {
        final config = _config(baseUrl: url).copyWith(
          conversationIdHeader: 'X-Session-Id',
          customHeaders: [
            {'name': 'x-session-id', 'value': 'stale'},
          ],
        );
        await ChatApiService.generateText(
          config: config,
          modelId: 'test-model',
          prompt: 'hello',
          conversationId: url == _commandCode ? '对话' : 'chat-a',
        );
      }
    });
    expect(requests, hasLength(3));
    for (final request in requests) {
      expect(request.headers.value('X-Conversation-Id'), isNull);
    }
    expect(requests.first.headers.value('X-Session-Id'), 'chat-a');
    expect(requests.first.headers.value(_commandHeader), isNull);
    expect(requests[1].headers.value('x-opencode-session'), 'chat-a');
    expect(requests[1].headers.value('X-Session-Id'), 'chat-a');
    final session = requests.last.headers.value(_commandHeader);
    expect(session, isNotNull);
    expect(requests.last.headers.value('X-Session-Id'), session);
  });

  test('OpenCode session header is limited to the official host', () {
    for (final host in [
      'example.com',
      'opencode.ai.example.com',
      'fakeopencode.ai',
    ]) {
      expect(
        providerSessionHeaders(
          _config(baseUrl: 'https://$host/zen/go/v1'),
          conversationId: 'chat',
        ),
        isNull,
      );
    }
    expect(
      providerSessionHeaders(
        _config(baseUrl: 'https://OPENCODE.AI/zen/go/v1'),
        conversationId: 'chat',
      ),
      {'x-opencode-session': 'chat'},
    );
  });

  test(
    'imported Command Code IDs are stable and fit the header limit',
    () async {
      final config = _config(baseUrl: _commandCode);
      final longest = 'x' * 256;
      final ids = [
        longest,
        '${longest}a',
        '${longest}b',
        '对话',
        '对话',
        'chat\n1',
        'chat-a',
        'chat-a ',
        ' chat-a',
        'chat-a ',
      ];
      final requests = await _captureRequests(() async {
        for (final id in ids) {
          await ChatApiService.generateText(
            config: config,
            modelId: 'test-model',
            prompt: 'hello',
            conversationId: id,
            extraHeaders: {'X-Conversation-Id': id},
          );
        }
      });
      final sessions = requests
          .map((r) => r.headers.value(_commandHeader))
          .toList();
      expect(sessions, everyElement(matches(r'^[ -~]{1,256}$')));
      expect(sessions.first, longest);
      expect(sessions[1], isNot(sessions[2]));
      expect(sessions[3], sessions[4]);
      expect(sessions[6], 'chat-a');
      expect(sessions[7], sessions[9]);
      expect(sessions.toSet(), hasLength(ids.toSet().length));
      expect(requests[3].headers.value('X-Conversation-Id'), sessions[3]);
    },
  );

  test('other hosts and non-text routes get no Command Code session', () async {
    SharedPreferences.setMockInitialValues({});
    final configs = [
      for (final url in [
        'https://api.commandcode.ai.example.com/provider/v1',
        'https://fakeapi.commandcode.ai/provider/v1',
        'https://api.commandcode.ai/v1',
        'http://api.commandcode.ai/provider/v1',
        'https://api.commandcode.ai:8443/provider/v1',
      ])
        _config(baseUrl: url),
      for (final path in [
        '/systemone',
        '/images/generations',
        '/responses/compact',
      ])
        _config(baseUrl: _commandCode).copyWith(chatPath: path),
    ];
    final requests = await _captureRequests(() async {
      for (final config in configs) {
        await ChatApiService.generateText(
          config: config,
          modelId: 'test-model',
          prompt: 'hello',
          conversationId: 'chat-a',
        );
        await ProviderManager.testConnection(config, 'test-model');
      }
      final provider = _config(baseUrl: _commandCode).copyWith(
        modelOverrides: const {
          'embed-model': {'type': 'embedding'},
        },
      );
      await ProviderManager.testConnection(provider, 'embed-model');
      await ProviderManager.listModels(provider);
    });
    expect(requests, hasLength(2 * configs.length + 2));
    expect(
      requests.map((r) => r.headers.value(_commandHeader)),
      everyElement(isNull),
    );
  });

  group('OpenCode', () => _testSessions(_openCode, 'x-opencode-session'));
  group('Command Code', () => _testSessions(_commandCode, _commandHeader));
}

void _testSessions(String baseUrl, String header) {
  for (final route in [
    (kind: ProviderKind.openai, responses: false, path: 'chat/completions'),
    (kind: ProviderKind.openai, responses: true, path: 'responses'),
    (kind: ProviderKind.claude, responses: false, path: 'messages'),
  ]) {
    test(
      '${route.path} uses stable conversation IDs and separate task IDs',
      () async {
        final config = _config(
          baseUrl: baseUrl,
          kind: route.kind,
          responses: route.responses,
        );
        final requests = await _captureRequests(() async {
          for (final id in ['chat-a', 'chat-a', 'chat-b', null, '  ']) {
            final result = await ChatApiService.generateText(
              config: config,
              modelId: 'test-model',
              prompt: 'hello',
              conversationId: id,
            );
            expect(result, 'ok');
          }
          final manual = config.copyWith(
            customHeaders: [
              {'name': header.toUpperCase(), 'value': 'manual'},
            ],
            modelOverrides: {
              if (baseUrl == _commandCode)
                'test-model': {
                  'headers': [
                    {'name': header.toLowerCase(), 'value': 'model'},
                  ],
                },
            },
          );
          await ChatApiService.generateText(
            config: manual,
            extraHeaders: {header: 'assistant', 'X-Conversation-Id': 'chat-a'},
            modelId: 'test-model',
            prompt: 'hello',
            conversationId: 'chat-a',
          );
          if (baseUrl == _commandCode) {
            await ProviderManager.testConnection(config, 'test-model');
            await ProviderManager.testConnection(manual, 'test-model');
          }
        });
        final headers = requests.map((r) => r.headers.value(header)).toList();
        expect(headers.take(3), ['chat-a', 'chat-a', 'chat-b']);
        expect(requests[5].headers.value('X-Conversation-Id'), 'chat-a');
        expect(headers[5], baseUrl == _commandCode ? 'chat-a' : 'manual');
        final uuid = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        );
        final generated = [headers[3], headers[4], ...headers.skip(6)];
        expect(generated, hasLength(baseUrl == _commandCode ? 4 : 2));
        expect(generated, everyElement(matches(uuid)));
        expect(generated.toSet(), hasLength(generated.length));
        expect(
          requests.map((r) => r.path),
          everyElement('${Uri.parse(baseUrl).path}/${route.path}'),
        );
      },
    );
  }

  for (final conversationId in ['chat-a', null]) {
    test(
      'stream tool follow-up and retry reuse session $conversationId',
      () async {
        final headers = <String?>[];
        var toolCalls = 0;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((request) async {
          headers.add(request.headers.value(header));
          await request.drain<void>();
          // Retry both the initial model round and the tool follow-up round.
          if (headers.length == 1 || headers.length == 3) {
            request.response.statusCode = 429;
            request.response.write('retry');
          } else {
            request.response.headers.contentType = ContentType(
              'text',
              'event-stream',
            );
            final toolRound = headers.length == 2;
            final delta = toolRound
                ? {
                    'tool_calls': [
                      {
                        'index': 0,
                        'id': 'call_1',
                        'type': 'function',
                        'function': {'name': 'get_time', 'arguments': '{}'},
                      },
                    ],
                  }
                : {'content': 'ok'};
            final event = {
              'choices': [
                {
                  'index': 0,
                  'delta': delta,
                  'finish_reason': toolRound ? 'tool_calls' : 'stop',
                },
              ],
            };
            request.response.write(
              'data: ${jsonEncode(event)}\n\ndata: [DONE]\n\n',
            );
          }
          await request.response.close();
        });
        final chunks = await HttpOverrides.runZoned(
          () => ChatApiService.sendMessageStream(
            config: _config(baseUrl: baseUrl),
            modelId: 'test-model',
            conversationId: conversationId,
            messages: const [
              {'role': 'user', 'content': 'hello'},
            ],
            tools: const [
              {
                'type': 'function',
                'function': {
                  'name': 'get_time',
                  'parameters': {
                    'type': 'object',
                    'properties': <String, dynamic>{},
                  },
                },
              },
            ],
            onToolCall: (name, args, {toolCallId}) async {
              toolCalls++;
              return '12:34';
            },
            retryOverride: AutoRetryOptions(
              enabled: true,
              maxRetries: 2,
              initialDelayMs: 0,
              multiplier: 1,
              maxDelayMs: 0,
              jitter: false,
              retryOnNetworkError: true,
              retryStatusCodes: {429},
              retryKeywords: const [],
              stopKeywords: const [],
            ),
          ).toList(),
          createHttpClient: _Loopback(server.port).createHttpClient,
        );
        expect(headers, hasLength(4));
        expect(headers.first, isNotEmpty);
        expect(headers, everyElement(conversationId ?? headers.first));
        expect(toolCalls, 1);
        expect(chunks.whereType<TextDelta>().map((e) => e.text).join(), 'ok');
      },
    );
  }
}
