import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';
import '../search_service.dart';
import '../web_fetch.dart';

class PerplexitySearchService extends SearchService<PerplexityOptions>
    implements WebFetchCapable<PerplexityOptions> {
  PerplexitySearchService({super.client});

  @override
  String get name => 'Perplexity';

  @override
  Widget description(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Text(
      l10n.searchProviderPerplexityDescription,
      style: const TextStyle(fontSize: 12),
    );
  }

  @override
  Future<SearchResult> search({
    required String query,
    required SearchCommonOptions commonOptions,
    required PerplexityOptions serviceOptions,
  }) async {
    try {
      final body = <String, dynamic>{
        'query': query,
        'max_results': commonOptions.resultSize.clamp(1, 20),
      };

      if (serviceOptions.country != null &&
          serviceOptions.country!.trim().isNotEmpty) {
        body['country'] = serviceOptions.country!.trim();
      }
      if (serviceOptions.searchDomainFilter != null &&
          serviceOptions.searchDomainFilter!.isNotEmpty) {
        body['search_domain_filter'] = serviceOptions.searchDomainFilter;
      }
      if (serviceOptions.maxTokensPerPage != null) {
        body['max_tokens_per_page'] = serviceOptions.maxTokensPerPage;
      }

      final response = await withHttpClient(
        (client) => client
            .post(
              Uri.parse('https://api.perplexity.ai/search'),
              headers: {
                'Authorization':
                    'Bearer ${serviceOptions.effectiveApiKey(serviceOptions.apiKey)}',
                'Content-Type': 'application/json',
                'X-Pplx-Integration': 'kelivo',
              },
              body: jsonEncode(body),
            )
            .timeout(Duration(milliseconds: commonOptions.timeout)),
      );

      if (response.statusCode != 200) {
        throw Exception('API request failed: ${response.statusCode}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final resultsList = (data['results'] as List?) ?? const <dynamic>[];
      // Support both single-query (list of items) and multi-query (list of lists)
      final flat = <Map<String, dynamic>>[];
      for (final item in resultsList) {
        if (item is List) {
          for (final sub in item) {
            if (sub is Map<String, dynamic>) flat.add(sub);
          }
        } else if (item is Map<String, dynamic>) {
          flat.add(item);
        }
      }

      final items = flat.take(commonOptions.resultSize).map((m) {
        return SearchResultItem(
          title: (m['title'] ?? '').toString(),
          url: (m['url'] ?? '').toString(),
          text: (m['snippet'] ?? '').toString(),
        );
      }).toList();

      return SearchResult(items: items);
    } catch (e) {
      throw Exception('Perplexity search failed: $e');
    }
  }

  @override
  Future<WebFetchPage> fetch({
    required String url,
    required SearchCommonOptions commonOptions,
    required PerplexityOptions serviceOptions,
  }) async {
    try {
      final apiKey = serviceOptions.effectiveApiKey(serviceOptions.apiKey);
      final data = await postFetchJson(
        Uri.parse('https://api.perplexity.ai/v1/context'),
        headers: {'Authorization': 'Bearer $apiKey'},
        body: {
          'urls': [url],
          'formats': ['markdown'],
          // Kelivo caches pages for continuation. Avoid a two-day-old snapshot.
          'max_age_seconds': 0,
          'timeout_ms': commonOptions.timeout.clamp(1000, 120000),
        },
        commonOptions: commonOptions,
      );
      final results = (data['results'] as List?) ?? const [];
      if (results.isEmpty) throw Exception('no content returned');
      final page = results.first as Map;
      // The Context API also returns HTTP 200 for failed URLs.
      final status = page['status'] as Map?;
      if (status?['type'] != 'ok') {
        final code = status?['status_code'];
        final message = status?['message'];
        throw Exception(
          [
            status?['type'] ?? 'missing fetch status',
            if (code != null) 'HTTP $code',
            if (message != null) message,
          ].join(': '),
        );
      }
      final metadata = page['metadata'] as Map?;
      final content = page['markdown'] as String? ?? '';
      return WebFetchPage(
        url: metadata?['source_url'] ?? page['url'] ?? url,
        title: metadata?['title'] ?? firstMarkdownHeading(content),
        content: content,
      );
    } catch (e) {
      throw Exception('Perplexity fetch failed: $e');
    }
  }
}
