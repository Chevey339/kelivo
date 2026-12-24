import 'package:http/http.dart' as http;

import '../../../../models/model_spec.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../utils/provider_url.dart';
import '../../../model_spec/llamacpp_discovery.dart';
import '../../reasoning/reasoning_dialects.dart';

/// Prepare the override layer shared by the initial request and tool rounds.
/// llama.cpp merges template kwargs with server defaults. A false switch
/// alone can leave a default positive effort in place. The top-level "none"
/// clears that effort, while the switch disables the template itself.
void prepareLlamaCppOverrides(
  Map<String, dynamic> body,
  ModelSpec spec,
  ReasoningRequest request,
  LlamaCppModel? model,
) {
  body.remove('model');
  final raw = body['chat_template_kwargs'];
  final kwargs = raw is Map
      ? Map<String, dynamic>.from(raw)
      : <String, dynamic>{};
  final toggle = kwargs['enable_thinking'] ?? body['enable_thinking'];
  final effort = body['reasoning_effort'] ?? kwargs['reasoning_effort'];
  final selected =
      spec.supportsReasoning &&
      spec.reasoning.dialect == ReasoningDialect.openaiReasoningEffort &&
      request.level != ReasoningLevel.auto;
  if (!selected && toggle == null && effort == null) return;

  final off = selected
      ? resolveReasoning(spec, request).effective == ReasoningLevel.off
      : toggle == false || effort == 'none' || effort == 'off';
  body.remove('enable_thinking');
  kwargs.remove('reasoning_effort');
  if (selected) {
    // The existing Chat Completions dialect writes the selected effort.
    body.remove('reasoning_effort');
  } else if (off) {
    body['reasoning_effort'] = 'none';
  } else if (effort != null) {
    body['reasoning_effort'] = effort;
  }
  if (toggle != null || model?.thinkingSwitch == true) {
    kwargs['enable_thinking'] = !off;
  }
  if (kwargs.isNotEmpty) {
    body['chat_template_kwargs'] = kwargs;
  } else if (raw is Map) {
    body.remove('chat_template_kwargs');
  }
  for (final key in ['reasoning_budget_tokens', 'thinking_budget_tokens']) {
    if (off || (selected && body[key] == 0)) body.remove(key);
  }
}

/// Standalone servers can answer any model ID with their current worker.
/// Check immediately before each POST, including retries and tool rounds.
class LlamaCppChatClient extends http.BaseClient {
  LlamaCppChatClient(this._inner, this._config, this._id);

  final http.Client _inner;
  final ProviderConfig _config;
  final String _id;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method != 'POST' ||
        request.url != Uri.parse(resolveRequestUrl(_config))) {
      throw LlamaCppFailure.invalid;
    }
    request.followRedirects = false;
    if (request.headers['Authorization']?.trim() == 'Bearer') {
      request.headers.remove('Authorization');
    }
    final catalog = _config.llamaCatalog!;
    await catalog.validateModel(_config, _id, request.headers);
    final response = await _inner.send(request);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.listen(null).cancel();
      if (response.statusCode == 400 || response.statusCode == 404) {
        await catalog.refresh(_config);
        if (!catalog.entries.containsKey(_id)) {
          throw LlamaCppFailure.unavailable;
        }
      }
      throw http.ClientException('llama.cpp HTTP ${response.statusCode}');
    }
    return response;
  }
}
