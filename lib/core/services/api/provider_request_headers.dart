import '../../models/provider_oauth.dart';
import 'package:uuid/uuid.dart';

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
  final id = conversationId?.trim() ?? '';
  if (id.isNotEmpty && isConversationHeaderName(config.conversationIdHeader)) {
    // Keep the canonical key until the protected layer is merged.
    extraHeaders = {
      if (extraHeaders != null)
        for (final entry in extraHeaders.entries)
          if (entry.key.toLowerCase() != 'x-conversation-id')
            entry.key: entry.value,
      'X-Conversation-Id': id,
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
