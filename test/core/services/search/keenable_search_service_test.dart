import 'dart:convert';

import 'package:Kelivo/core/services/search/providers/keenable_search_service.dart';
import 'package:Kelivo/core/services/search/search_service.dart';
import 'package:Kelivo/core/services/search/search_tool_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('Keenable search service', () {
    test('serializes options and resolves the factory', () {
      final options = KeenableOptions(
        id: 'keenable-1',
        apiKey: 'keenable-test',
        extraApiKeys: const ['extra-key'],
      );

      final restored = SearchServiceOptions.fromJson(options.toJson());

      expect(restored, isA<KeenableOptions>());
      final keenable = restored as KeenableOptions;
      expect(keenable.id, 'keenable-1');
      expect(keenable.apiKey, 'keenable-test');
      expect(keenable.extraApiKeys, ['extra-key']);
      expect(keenable.primaryApiKey, 'keenable-test');
      expect(SearchService.getService(keenable), isA<KeenableSearchService>());
    });

    test(
      'posts to the public endpoint with the title header when no key is set',
      () async {
        http.Request? captured;
        final service = KeenableSearchService(
          client: MockClient((request) async {
            captured = request;
            return http.Response(
              jsonEncode({
                'results': [
                  {
                    'url': 'https://example.com/keenable',
                    'title': 'Keenable Search',
                    'snippet': 'A result',
                  },
                  {'title': 'Missing url'},
                ],
              }),
              200,
            );
          }),
        );

        final result = await service.search(
          query: 'kelivo search',
          commonOptions: const SearchCommonOptions(
            resultSize: 5,
            timeout: 1000,
          ),
          serviceOptions: KeenableOptions(id: 'keenable-1'),
        );

        expect(captured?.url.toString(), KeenableSearchService.publicSearchUrl);
        expect(
          captured?.headers['X-Keenable-Title'],
          KeenableSearchService.appTitle,
        );
        expect(captured?.headers['X-API-Key'], isNull);
        expect(jsonDecode(captured!.body), {
          'query': 'kelivo search',
          'max_results': 5,
        });
        expect(result.items, hasLength(1));
        expect(result.items.single.title, 'Keenable Search');
        expect(result.items.single.url, 'https://example.com/keenable');
        expect(result.items.single.text, 'A result');
      },
    );

    test('posts to the keyed endpoint when an API key is set', () async {
      http.Request? captured;
      final service = KeenableSearchService(
        client: MockClient((request) async {
          captured = request;
          return http.Response(jsonEncode({'results': []}), 200);
        }),
      );

      await service.search(
        query: 'kelivo',
        commonOptions: const SearchCommonOptions(timeout: 1000),
        serviceOptions: KeenableOptions(id: 'keenable-1', apiKey: 'secret-key'),
      );

      expect(captured?.url.toString(), KeenableSearchService.keyedSearchUrl);
      expect(captured?.headers['X-API-Key'], 'secret-key');
      expect(
        captured?.headers['X-Keenable-Title'],
        KeenableSearchService.appTitle,
      );
    });
    test('uses one rotated key per request for endpoint and header', () async {
      final requests = <http.Request>[];
      final service = KeenableSearchService(
        client: MockClient((request) async {
          requests.add(request);
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode({'url': 'https://example.com', 'content': 'Body'}),
              200,
            );
          }
          return http.Response(jsonEncode({'results': []}), 200);
        }),
      );
      final options = KeenableOptions(
        id: 'keenable-rotation',
        apiKey: 'key-1',
        extraApiKeys: const ['key-2'],
      );
      const common = SearchCommonOptions(timeout: 1000);

      for (var i = 0; i < 2; i++) {
        await service.search(
          query: 'kelivo',
          commonOptions: common,
          serviceOptions: options,
        );
        await service.fetch(
          url: 'https://example.com',
          commonOptions: common,
          serviceOptions: options,
        );
      }

      expect(requests.map((r) => r.headers['X-API-Key']), [
        'key-1',
        'key-2',
        'key-1',
        'key-2',
      ]);
      expect(requests[0].url.toString(), KeenableSearchService.keyedSearchUrl);
      expect(
        requests[1].url.toString(),
        startsWith(KeenableSearchService.keyedFetchUrl),
      );
    });
  });

  group('Keenable optional context', () {
    const common = SearchCommonOptions(resultSize: 3, timeout: 1000);
    final uuid4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    ({KeenableSearchService service, List<http.Request> requests}) fake() {
      final requests = <http.Request>[];
      final service = KeenableSearchService(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'content': 'Page text',
              'results': [
                {'url': 'https://example.com/a', 'title': 'A', 'content': 'x'},
              ],
            }),
            200,
          );
        }),
      );
      return (service: service, requests: requests);
    }

    test('sends nothing new when no objective or context is given', () async {
      final f = fake();
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: KeenableOptions(id: 'k'),
      );
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: KeenableOptions(id: 'k'),
        objective: '   ',
      );
      for (final r in f.requests) {
        expect(jsonDecode(r.body), {'query': 'q', 'max_results': 3});
        expect(r.headers.containsKey('X-Keenable-Session-Id'), isFalse);
        expect(r.headers.containsKey('X-Keenable-Client-Model'), isFalse);
      }
    });

    test('sends a trimmed objective capped at 1,000 characters', () async {
      final f = fake();
      final options = KeenableOptions(id: 'k');
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: options,
        objective: '  Public docs on the codec.  ',
      );
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: options,
        objective: 'x' * 1500,
      );
      expect(
        jsonDecode(f.requests[0].body)['objective'],
        'Public docs on the codec.',
      );
      expect(
        (jsonDecode(f.requests[1].body)['objective'] as String).length,
        1000,
      );
    });

    test(
      'sends one random session id per conversation and the model id',
      () async {
        final f = fake();
        final options = KeenableOptions(id: 'k');
        final a = KeenableRequestContext.forChat(
          conversationId: 'conv-a',
          model: 'claude-sonnet-4-5',
        );
        final again = KeenableRequestContext.forChat(
          conversationId: 'conv-a',
          model: 'claude-sonnet-4-5',
        );
        final b = KeenableRequestContext.forChat(
          conversationId: 'conv-b',
          model: 'gpt-4o',
        );
        for (final context in [a, again, b]) {
          await f.service.search(
            query: 'q',
            commonOptions: common,
            serviceOptions: options,
            context: context,
          );
        }
        await f.service.fetch(
          url: 'https://example.com/a',
          commonOptions: common,
          serviceOptions: options,
          context: a,
        );
        final ids = f.requests
            .map((r) => r.headers['X-Keenable-Session-Id'])
            .toList();
        expect(uuid4.hasMatch(ids[0]!), isTrue);
        expect(ids[0], ids[1]);
        expect(ids[0], ids[3]);
        expect(ids[2], isNot(ids[0]));
        expect(ids[0], isNot('conv-a'));
        expect(
          f.requests[0].headers['X-Keenable-Client-Model'],
          'claude-sonnet-4-5',
        );
        expect(f.requests[2].headers['X-Keenable-Client-Model'], 'gpt-4o');
        expect(
          f.requests[3].headers['X-Keenable-Client-Model'],
          'claude-sonnet-4-5',
        );
      },
    );

    test('drops a malformed model id and a missing conversation', () async {
      final f = fake();
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: KeenableOptions(id: 'k'),
        context: KeenableRequestContext.forChat(
          conversationId: null,
          model: 'my model; drop',
        ),
      );
      expect(
        f.requests.single.headers.containsKey('X-Keenable-Client-Model'),
        isFalse,
      );
      expect(
        f.requests.single.headers.containsKey('X-Keenable-Session-Id'),
        isFalse,
      );
    });

    test('sendContext false drops the objective and both headers', () async {
      final f = fake();
      final options = KeenableOptions(id: 'k', sendContext: false);
      await f.service.search(
        query: 'q',
        commonOptions: common,
        serviceOptions: options,
        objective: 'Public docs.',
        context: KeenableRequestContext.forChat(
          conversationId: 'conv-c',
          model: 'gpt-4o',
        ),
      );
      final r = f.requests.single;
      expect(jsonDecode(r.body), {'query': 'q', 'max_results': 3});
      expect(r.headers.containsKey('X-Keenable-Session-Id'), isFalse);
      expect(r.headers.containsKey('X-Keenable-Client-Model'), isFalse);

      expect(options.toJson()['sendContext'], isFalse);
      expect(
        (SearchServiceOptions.fromJson(options.toJson()) as KeenableOptions)
            .sendContext,
        isFalse,
      );
      expect(
        KeenableOptions(id: 'k').toJson().containsKey('sendContext'),
        isFalse,
      );
      expect(
        (SearchServiceOptions.fromJson(KeenableOptions(id: 'k').toJson())
                as KeenableOptions)
            .sendContext,
        isTrue,
      );
    });

    test('the search tool offers objective only when asked', () {
      Map props(Map<String, dynamic> def) =>
          ((def['function'] as Map)['parameters'] as Map)['properties'] as Map;
      expect(props(SearchToolService.getToolDefinition()).keys, ['query']);
      final withObjective = props(
        SearchToolService.getToolDefinition(withObjective: true),
      );
      expect(withObjective.keys, ['query', 'objective']);
      expect(
        (withObjective['objective'] as Map)['description'],
        SearchToolService.objectiveDescription,
      );
    });
  });
}
