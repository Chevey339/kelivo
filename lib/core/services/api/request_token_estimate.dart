import 'dart:convert';
import 'dart:isolate';
import '../../providers/settings_provider.dart';
import '../../utils/token_estimator.dart';
import 'request_history_context.dart';

Future<int> estimateRequestInputAsync(
  Map<String, dynamic> body,
  ProviderKind kind,
) => Isolate.run(() => estimateRequestInput(body, kind));

bool _isVideo(Map part) {
  if (part['type'] == 'video_url' || part['type'] == 'input_video_reference') {
    return true;
  }
  final media =
      part['inlineData'] ??
      part['inline_data'] ??
      part['fileData'] ??
      part['file_data'];
  return media is Map &&
      (media['mimeType'] ?? media['mime_type'] ?? '').toString().startsWith(
        'video/',
      );
}

/// Cheap conservative bound for plain requests. String.length is constant
/// time; six JSON bytes per code unit covers escaping. Media needs the exact
/// projection, so callers skip this path when image context is present.
bool plainRequestBelowThreshold(Map<String, dynamic> body, double threshold) {
  var bytes = 0;
  bool visit(Object? value) {
    bytes += 8;
    if (value is String) {
      bytes += value.length * 6;
    } else if (value is List) {
      for (final item in value) {
        if (!visit(item)) return false;
      }
    } else if (value is Map) {
      if (_isVideo(value) ||
          value['type'] == 'compaction' ||
          value['type'] == 'image' ||
          value['type'] == 'image_url' ||
          value['type'] == 'input_image' ||
          value.containsKey('inline_data') ||
          value.containsKey('inlineData')) {
        return false;
      }
      for (final entry in value.entries) {
        bytes += entry.key.toString().length * 6 + 4;
        if (!visit(entry.value)) return false;
      }
    } else if (value is num) {
      bytes += 32;
    }
    return bytes < threshold * 4;
  }

  return visit(body);
}

/// A dispatched body already includes the final history and media projection.
Future<int> estimateSentRequestTotal(
  List<int> bodyBytes,
  ProviderKind kind,
  int outputBytes, {
  RequestTokenProjection? projection,
}) =>
    projection?.estimateTotal(outputBytes) ??
    Isolate.run(
      () =>
          _estimateWireInput(
            jsonDecode(utf8.decode(bodyBytes)) as Map<String, dynamic>,
            kind,
          ) +
          estimateTokensFromBytes(outputBytes),
    );

/// Counts the actual wire projection, including tools, but never tokenizes
/// base64 media bytes as text. Call after the existing image planner.
int estimateRequestInput(Map<String, dynamic> body, ProviderKind kind) =>
    _estimateWireInput(RequestHistoryContext.stripSources(body), kind);

int _estimateWireInput(Map<String, dynamic> wire, ProviderKind kind) =>
    projectRequestTokens(wire, kind).tokens;

/// A small, media-free copy for providers that may omit usage. Only encode
/// and count the remaining text if the response actually needs an estimate.
class RequestTokenProjection {
  const RequestTokenProjection._(this._input, this._imageTokens);
  final Map<String, dynamic> _input;
  final int _imageTokens;

  int get tokens => estimateTokens(jsonEncode(_input)) + _imageTokens;

  Future<int> estimateTotal(int outputBytes) =>
      Isolate.run(() => tokens + estimateTokensFromBytes(outputBytes));
}

RequestTokenProjection projectRequestTokens(
  Map<String, dynamic> wire,
  ProviderKind kind,
) {
  var visualAttachments = 0;
  dynamic countable(dynamic value) {
    if (value is List) return value.map(countable).toList();
    if (value is! Map) return value;
    final type = value['type'];
    // Encrypted state is not text tokens. Callers need a provider measurement
    // for a complete native-context count; never tokenize its base64 payload.
    if (type == 'compaction') return '[opaque native context]';
    if (type == 'redacted_thinking') return '[opaque reasoning]';
    final inline = value['inline_data'] ?? value['inlineData'];
    // Match the context preview's unknown-size visual allowance per clip.
    // Frame sampling is provider-specific, unrelated to container size.
    if (_isVideo(value) ||
        type == 'image' ||
        type == 'image_url' ||
        type == 'input_image' ||
        (inline is Map &&
            (inline['mime_type'] ?? inline['mimeType'] ?? '')
                .toString()
                .startsWith('image/'))) {
      visualAttachments++;
      return '[image]';
    }
    if ((inline is Map && inline['data'] is String) ||
        type == 'input_audio' ||
        type == 'video_read_call_output' ||
        type == 'input_file' ||
        (type == 'file' && value['file'] is Map) ||
        (type == 'document' &&
            value['source'] is Map &&
            value['source']['type'] == 'base64')) {
      // File and audio tokens depend on the provider's media processing.
      return '[attachment]';
    }
    return {
      for (final entry in value.entries)
        if (!(type == 'reasoning' && entry.key == 'encrypted_content') &&
            !(type == 'thinking' && entry.key == 'signature'))
          entry.key.toString(): countable(entry.value),
    };
  }

  final input = {
    for (final key in [
      'messages',
      'input',
      'contents',
      'system',
      'instructions',
      'systemInstruction',
      'system_instruction',
      'tools',
      'functions',
    ])
      if (wire[key] != null) key: countable(wire[key]),
  };
  return RequestTokenProjection._(
    input,
    visualAttachments * estimateImageTokens(kind),
  );
}

/// Read the provider-normalized output reservation from the actual request.
int normalizedRequestOutputReserve(
  Map<String, dynamic> body,
  int? modelMaximum,
) {
  final generation = body['generationConfig'];
  final raw =
      body['max_completion_tokens'] ??
      body['max_output_tokens'] ??
      body['max_tokens'] ??
      (generation is Map ? generation['maxOutputTokens'] : null);
  final configured = raw is num
      ? raw.toInt()
      : int.tryParse(raw?.toString() ?? '');
  if (configured != null && configured > 0) return configured;
  return modelMaximum == null ? 4096 : modelMaximum.clamp(1, 4096);
}
