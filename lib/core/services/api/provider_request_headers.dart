import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../../models/provider_oauth.dart';
import '../../providers/settings_provider.dart';

const String _openRouterAppReferer = 'https://github.com/Chevey339/kelivo';
const String _openRouterAppTitle = 'Kelivo';
const String _openRouterAppCategories = 'general-chat';

// Restrict overrides to simple extension names. Never replace transport or
// credential headers with a conversation identifier.
bool isConversationHeaderName(String name) =>
    RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(name) &&
    !const {
      'authorization',
      'proxy-authorization',
      'cookie',
      'set-cookie',
      'host',
      'content-length',
      'content-type',
      'transfer-encoding',
      'connection',
      'upgrade',
      'x-api-key',
      'api-key',
      'x-goog-api-key',
    }.contains(name.toLowerCase());

/// Resolve once per generation, before retries and tool follow-up rounds.
Map<String, String>? providerSessionHeaders(
  ProviderConfig config, {
  String? conversationId,
  Map<String, String>? extraHeaders,
}) {
  final host = Uri.tryParse(config.baseUrl)?.host.toLowerCase();
  final raw = conversationId ?? '';
  final id = raw.trim();
  if (id.isNotEmpty && isConversationHeaderName(config.conversationIdHeader)) {
    // Keep the canonical key until the protected layer is merged.
    extraHeaders = {
      if (extraHeaders != null)
        for (final entry in extraHeaders.entries)
          if (entry.key.toLowerCase() != 'x-conversation-id')
            entry.key: entry.value,
      'X-Conversation-Id':
          commandCodeSessionId(config, conversationId: conversationId) ??
          (id == raw && _isPrintableAscii(id)
              ? id
              : const Uuid().v5(Namespace.url.value, raw)),
    };
  }
  if (config.isOAuth) {
    final session = id.isEmpty ? const Uuid().v4() : id;
    return {
      if (config.oauthProvider == OAuthProvider.chatgpt) ...{
        'session-id': session,
        'thread-id': session,
        'x-client-request-id': session,
      },
      if (config.oauthProvider == OAuthProvider.grok) 'x-grok-conv-id': session,
      if (config.oauthProvider == OAuthProvider.claude)
        'X-Claude-Code-Session-Id': session,
      ...?extraHeaders,
    };
  }
  if (host != 'opencode.ai') return extraHeaders;
  return {
    'x-opencode-session': id.isEmpty ? const Uuid().v4() : id,
    ...?extraHeaders,
  };
}

bool _isCommandCode(Uri? url) =>
    url != null &&
    url.scheme == 'https' &&
    url.host == 'api.commandcode.ai' &&
    url.port == 443;

bool _isPrintableAscii(String value) =>
    value.codeUnits.every((c) => c >= 32 && c <= 126);

/// Resolve once per generation. Keep imported IDs distinct even when HTTP
/// would trim them or they exceed Command Code's 256 printable ASCII limit.
String? commandCodeSessionId(ProviderConfig config, {String? conversationId}) {
  if (!_isCommandCode(Uri.tryParse(config.baseUrl))) return null;
  final id = conversationId ?? '';
  final trimmed = id.trim();
  if (trimmed.isEmpty) return const Uuid().v4();
  if (id != trimmed || id.length > 256 || !_isPrintableAscii(id)) {
    return const Uuid().v5(
      Namespace.url.value,
      'https://api.commandcode.ai/$id',
    );
  }
  return id;
}

/// Use the final URL so file requests stay untouched, and apply the ID after
/// custom headers so a fixed value cannot merge unrelated conversations.
http.Client withCommandCodeSession(http.Client client, String? sessionId) =>
    sessionId == null ? client : _CommandCodeSessionClient(client, sessionId);

class _CommandCodeSessionClient extends http.BaseClient {
  _CommandCodeSessionClient(this._inner, this._sessionId);

  final http.Client _inner;
  final String _sessionId;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.method == 'POST' &&
        _isCommandCode(request.url) &&
        const {
          '/provider/v1/chat/completions',
          '/provider/v1/responses',
          '/provider/v1/messages',
        }.contains(request.url.path)) {
      request.headers['CommandCode-Session-Id'] = _sessionId;
      // A raw imported ID in the existing chat header can also fail in dart:io.
      final original = request.headers['X-Conversation-Id'];
      if (original != null && !_isPrintableAscii(original)) {
        request.headers['X-Conversation-Id'] = _sessionId;
      }
    }
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

bool isOpenRouterProvider(ProviderConfig config) {
  final host = Uri.tryParse(config.baseUrl)?.host.toLowerCase() ?? '';
  return host.contains('openrouter.ai');
}

Map<String, String> providerDefaultHeaders(ProviderConfig config) {
  if (!isOpenRouterProvider(config)) return const <String, String>{};
  return const <String, String>{
    'HTTP-Referer': _openRouterAppReferer,
    'X-OpenRouter-Title': _openRouterAppTitle,
    'X-OpenRouter-Categories': _openRouterAppCategories,
  };
}
