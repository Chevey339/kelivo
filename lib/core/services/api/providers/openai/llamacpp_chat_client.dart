import '../../../network/inline_response.dart';
import '../../../network/provider_http_exception.dart';
import 'package:dio/dio.dart' show CancelToken;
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
  // This layer is applied after custom reasoning JSON on every tool round.
  // Keep the wire ID bound to the model that passed discovery.
  body['model'] = spec.upstreamId;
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
  LlamaCppChatClient(this._inner, this._config, this._model, this._cancel);

  // Unstructured diagnostics can name a parameter or model containing
  // "context_length". Only accept an explicit statement of exhaustion.
  static final _overflowMessage = RegExp(
    r'^(?:request (?:\(\d+ tokens\) )?exceeds the available context size\b|'
    r'prompt is too long(?:[.:]|$)|context length exceeded(?:[.:]|$))',
    caseSensitive: false,
  );

  final http.Client _inner;
  final ProviderConfig _config;
  final LlamaCppModel _model;
  final CancelToken _cancel;

  @override
  void close() => _inner.close();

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
    await catalog.validateModel(
      _config,
      _model.id,
      request.headers,
      prepared: _model,
      cancelToken: _cancel,
    );
    if (_cancel.isCancelled) throw _cancel.cancelError!;
    final response = await _inner.send(request);
    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;

    // Server errors may echo a prompt, an absolute model path or credentials.
    // Forward only the typed status, retry veto and a known capacity signal.
    final veto =
        response.headers['x-should-retry']?.trim().toLowerCase() == 'false';
    final safe = http.Response(
      '',
      status,
      headers: {if (veto) 'x-should-retry': 'false'},
    );
    var reason = status == 413 ? 'request_too_large' : 'request_failed';
    if (status == 400 || status == 404 || status == 422) {
      try {
        final data = await decodeInlineResponseJson(
          response.stream,
          maxBytes: 64 * 1024,
        );
        final error = data is Map ? data['error'] : null;
        if (error is Map) {
          final kinds = {error['type'], error['code']}.whereType<String>();
          final message = error['message'];
          if (kinds.contains('model_not_found') ||
              kinds.contains('model_not_available') ||
              (status == 400 &&
                  error['type'] == 'invalid_request_error' &&
                  message == "model '${_model.id}' not found")) {
            await catalog.refresh(_config, cancelToken: _cancel);
            throw LlamaCppFailure.unavailable;
          }
          if (kinds.contains('exceed_context_size_error') ||
              kinds.contains('context_length_exceeded') ||
              (kinds.isEmpty &&
                  message is String &&
                  _overflowMessage.hasMatch(message))) {
            reason = 'context_length_exceeded';
          }
        }
      } on FormatException {
        // Invalid, oversized or non-JSON diagnostics still carry a valid status.
      } on StateError {
        // An empty error stream has no JSON value.
      }
    } else {
      await response.stream.listen(null).cancel();
    }
    if (_cancel.isCancelled) throw _cancel.cancelError!;
    throw ProviderHttpException(safe, reason);
  }
}
