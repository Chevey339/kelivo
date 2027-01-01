import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../l10n/app_localizations.dart';
import '../search_service.dart';
import '../web_fetch.dart';

/// Optional context sent to Keenable only: a random id that groups one
/// conversation's searches and page reads, and the model the app is running.
/// Both are validated and left out when missing or malformed.
class KeenableRequestContext {
  const KeenableRequestContext({this.sessionId, this.clientModel});

  final String? sessionId;
  final String? clientModel;

  static const int _maxSessions = 256;
  static final RegExp _sessionIdPattern = RegExp(r'^[A-Za-z0-9._-]{8,64}$');
  static final RegExp _clientModelPattern = RegExp(
    r'^[A-Za-z0-9._:/@+-]{1,100}$',
  );
  static final Map<String, String> _sessions = <String, String>{};

  /// One random uuid4 per conversation for the life of the app. It is not the
  /// conversation's stored id, so nothing Keenable receives maps to saved chats.
  static String? _sessionFor(String? conversationId) {
    if (conversationId == null || conversationId.isEmpty) return null;
    final existing = _sessions[conversationId];
    if (existing != null) return existing;
    if (_sessions.length >= _maxSessions) {
      _sessions.remove(_sessions.keys.first);
    }
    return _sessions[conversationId] = const Uuid().v4();
  }

  factory KeenableRequestContext.forChat({
    String? conversationId,
    String? model,
  }) {
    final clientModel = model?.trim();
    return KeenableRequestContext(
      sessionId: _sessionFor(conversationId),
      clientModel:
          clientModel != null && _clientModelPattern.hasMatch(clientModel)
          ? clientModel
          : null,
    );
  }

  Map<String, String> get headers => {
    if (sessionId != null && _sessionIdPattern.hasMatch(sessionId!))
      'X-Keenable-Session-Id': sessionId!,
    if (clientModel != null && _clientModelPattern.hasMatch(clientModel!))
      'X-Keenable-Client-Model': clientModel!,
  };
}

class KeenableSearchService extends SearchService<KeenableOptions>
    implements WebFetchCapable<KeenableOptions> {
  static const String publicSearchUrl =
      'https://api.keenable.ai/v1/search/public';
  static const String keyedSearchUrl = 'https://api.keenable.ai/v1/search';
  static const String publicFetchUrl =
      'https://api.keenable.ai/v1/fetch/public';
  static const String keyedFetchUrl = 'https://api.keenable.ai/v1/fetch';
  static const String appTitle = 'Kelivo';
  static const int maxObjectiveLength = 1000;

  KeenableSearchService({super.client});

  @override
  String get name => 'Keenable';

  @override
  Widget description(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Text(
      l10n.searchProviderKeenableDescription,
      style: const TextStyle(fontSize: 12),
    );
  }

  // Resolve the key once per request: effectiveApiKey advances the rotator.
  String _resolveApiKey(KeenableOptions serviceOptions) =>
      serviceOptions.effectiveApiKey(serviceOptions.apiKey).trim();

  Map<String, String> _headers(
    String apiKey,
    KeenableOptions serviceOptions,
    KeenableRequestContext? context,
  ) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'X-Keenable-Title': appTitle,
    };
    if (apiKey.isNotEmpty) {
      headers['X-API-Key'] = apiKey;
    }
    if (serviceOptions.sendContext && context != null) {
      headers.addAll(context.headers);
    }
    return headers;
  }

  @override
  Future<SearchResult> search({
    required String query,
    required SearchCommonOptions commonOptions,
    required KeenableOptions serviceOptions,
    String? objective,
    KeenableRequestContext? context,
  }) async {
    try {
      final apiKey = _resolveApiKey(serviceOptions);
      final trimmedObjective = (objective ?? '').trim();
      final response = await withHttpClient(
        (client) => client
            .post(
              Uri.parse(apiKey.isNotEmpty ? keyedSearchUrl : publicSearchUrl),
              headers: _headers(apiKey, serviceOptions, context),
              body: jsonEncode({
                'query': query,
                'max_results': commonOptions.resultSize,
                if (trimmedObjective.isNotEmpty && serviceOptions.sendContext)
                  'objective': trimmedObjective.length > maxObjectiveLength
                      ? trimmedObjective.substring(0, maxObjectiveLength)
                      : trimmedObjective,
              }),
            )
            .timeout(Duration(milliseconds: commonOptions.timeout)),
      );

      if (response.statusCode != 200) {
        throw Exception('API request failed: ${response.statusCode}');
      }

      final data = jsonDecode(response.body);
      final results = (data['results'] as List?) ?? const [];
      final items = results
          .map((item) {
            final result = (item as Map).cast<String, dynamic>();
            return SearchResultItem(
              title: (result['title'] ?? '').toString(),
              url: (result['url'] ?? result['link'] ?? '').toString(),
              text:
                  (result['snippet'] ??
                          result['content'] ??
                          result['description'] ??
                          '')
                      .toString(),
            );
          })
          .where((item) => item.url.trim().isNotEmpty)
          .toList();

      return SearchResult(items: items);
    } catch (e) {
      throw Exception('Keenable search failed: $e');
    }
  }

  @override
  Future<WebFetchPage> fetch({
    required String url,
    required SearchCommonOptions commonOptions,
    required KeenableOptions serviceOptions,
    KeenableRequestContext? context,
  }) async {
    try {
      final apiKey = _resolveApiKey(serviceOptions);
      final endpoint = apiKey.isNotEmpty ? keyedFetchUrl : publicFetchUrl;
      final uri = Uri.parse(endpoint).replace(
        queryParameters: {
          'url': url,
          'max_chars': webFetchMaxContentLength.toString(),
        },
      );
      final response = await withHttpClient(
        (client) => client
            .get(uri, headers: _headers(apiKey, serviceOptions, context))
            .timeout(Duration(milliseconds: commonOptions.timeout)),
      );
      if (response.statusCode != 200) {
        throw Exception('API request failed: ${response.statusCode}');
      }
      final data = jsonDecode(response.body);
      if (data is! Map) {
        throw Exception('no content returned');
      }
      final page = data.cast<String, dynamic>();
      final content =
          (page['content'] ??
                  page['text'] ??
                  page['markdown'] ??
                  page['snippet'] ??
                  '')
              .toString();
      if (content.trim().isEmpty) {
        throw Exception('no content returned');
      }
      return WebFetchPage(
        url: (page['url'] ?? url).toString(),
        title: (page['title'] ?? '').toString(),
        content: content,
      );
    } catch (e) {
      throw Exception('Keenable fetch failed: $e');
    }
  }
}
