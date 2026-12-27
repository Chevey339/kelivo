part of 'claude_oauth_request.dart';

/// Kept on the local request, never serialized as model input. A tool round
/// or a retry belongs to the same prompt, even when a client is reused.
class ClaudeMessagesRequest extends http.Request {
  ClaudeMessagesRequest(Uri url, this.turn) : super('POST', url);
  final ClaudeOAuthTurn turn;
}

class ClaudeOAuthTurn {
  late final _promptId = const Uuid().v4();
  String? _previousRequest;
  String? _previousMessage;
  static final _requestId = RegExp(r'^req_[A-Za-z0-9_-]{1,36}$');
  static final _messageId = RegExp(r'^msg_[A-Za-z0-9_]{1,64}$');

  void recordReply(String? requestId, Object? messageId) {
    _previousRequest = requestId != null && _requestId.hasMatch(requestId)
        ? requestId
        : null;
    _previousMessage = messageId is String && _messageId.hasMatch(messageId)
        ? messageId
        : null;
  }

  /// Prefix the tool names while counting prompts. A tool_result is a
  /// continuation even though it travels under the user role.
  String _stamp(
    List messages,
    Map<String, String> headers, {
    required bool main,
  }) {
    var prompts = 0;
    final used = <String>{};
    const maxHeaderBytes = 7 * 1024;
    final names = StringBuffer('[');
    for (final message in messages.whereType<Map>()) {
      final content = message['content'];
      var prompt =
          message['role'] == 'user' &&
          message['clear_at'] != 'next_user_message';
      if (content is List) {
        for (final block in content.whereType<Map>()) {
          if (block['type'] == 'tool_result') prompt = false;
          if (block['type'] != 'tool_use' || block['name'] is! String) continue;
          final name = encodeClaudeOAuthToolName(block['name'] as String);
          block['name'] = name;
          if (message['role'] != 'assistant' ||
              used.length >= 64 ||
              name.length > 256 ||
              used.contains(name) ||
              // Skip encoding if even the unescaped name cannot fit.
              names.length + name.length + ',{"name":""}]'.length >
                  maxHeaderBytes ||
              name.codeUnits.any((c) => c > 127)) {
            continue;
          }
          final entry = jsonEncode({'name': name});
          if (names.length + entry.length + 2 > maxHeaderBytes) continue;
          if (used.isNotEmpty) names.write(',');
          names.write(entry);
          used.add(name);
        }
      }
      if (prompt) prompts++;
    }
    names.write(']');
    headers['x-claude-code-sandy-plover'] = names.toString();
    headers['x-claude-1p-request-class'] = main ? 'main' : 'summary-extraction';
    headers['x-claude-code-request-class'] = main ? 'main' : 'auxiliary';
    headers['x-client-request-id'] = const Uuid().v4();
    headers.remove('x-claude-code-prompt-id');
    if (!main || prompts == 0) return '';
    headers['x-claude-code-prompt-id'] = _promptId;
    final previous = _previousRequest == null
        ? ''
        : ' cc_prev_req=$_previousRequest;';
    return '$previous cc_prompt_id=$_promptId; cc_turn_origin=human;'
        ' cc_prompt_index=$prompts; cc_turn_index=$prompts;';
  }
}
