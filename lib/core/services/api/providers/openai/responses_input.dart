import '../../../../models/provider_oauth.dart';
import '../../../../providers/settings_provider.dart';

/// Only response items and shell output entries have this read-only field.
/// The item is already a wire copy. Nested tool arguments and schema fields
/// named created_by belong to the caller.
void stripResponsesOutputMetadata(Map item) {
  item.remove('created_by');
  if (item['type'] == 'shell_call_output' && item['output'] is List) {
    item['output'] = [
      for (final entry in item['output'] as List)
        if (entry is Map && entry.containsKey('created_by'))
          Map.of(entry)..remove('created_by')
        else
          entry,
    ];
  }
}

final _gptVersion = RegExp(r'^gpt-(\d+)(?:\.(\d+))?(?:-|$)');

/// Run after history replacement so the developer message isn't moved to the
/// end or duplicated on a tool continuation. Both callers own a fresh input
/// list from RequestHistoryContext.stripSources.
void prepareResponsesInput(
  Map<String, dynamic> body,
  ProviderConfig config, {
  Map<String, dynamic> overrides = const {},
}) {
  final input = body['input'];
  if (input is! List || input.isEmpty) return;
  final codex = config.oauthProvider == OAuthProvider.chatgpt;
  // Codex uses its own existing pass over the input at authentication.
  if (!codex) {
    for (final item in input.whereType<Map>()) {
      stripResponsesOutputMetadata(item);
    }
  }

  // GPT-6.2+ places top-level instructions after cacheable input. Only move
  // app-generated instructions on stateless first-party requests.
  if (!codex && Uri.tryParse(config.baseUrl)?.host != 'api.openai.com') return;
  final version = _gptVersion.firstMatch(body['model'].toString());
  if (version == null) return;
  final major = int.tryParse(version[1]!) ?? 0;
  final minor = int.tryParse(version[2] ?? '') ?? 0;
  if (major < 6 || major == 6 && minor < 2) return;
  // History replacement rebuilds instructions after custom body merging.
  // An explicit per-request override still takes precedence.
  if (overrides.containsKey('instructions')) {
    body['instructions'] = overrides['instructions'];
    return;
  }
  final instructions = body['instructions'];
  if (instructions is! String ||
      instructions.isEmpty ||
      overrides.containsKey('input') ||
      overrides.containsKey('model') ||
      body['conversation'] != null ||
      body['previous_response_id'] != null) {
    return;
  }
  body.remove('instructions');
  input.insert(0, <String, dynamic>{
    'type': 'message',
    'role': 'developer',
    'content': [
      {'type': 'input_text', 'text': instructions},
    ],
  });
}
