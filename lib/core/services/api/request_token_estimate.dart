import 'dart:convert';
import 'dart:isolate';

import 'package:collection/collection.dart';

import '../../providers/settings_provider.dart';
import '../../utils/token_estimator.dart';
import 'providers/google_gemini.dart' show extractYouTubeUrls;
import 'request_history_context.dart';

Future<int> estimateRequestInputAsync(
  Map<String, dynamic> body,
  ProviderKind kind,
) => Isolate.run(() => estimateRequestInput(body, kind));

/// Only a video round needs a snapshot for the next tool request. The
/// counting isolate copies mutable containers while sharing immutable strings.
/// Keep the actual media identities, since the countable placeholders would
/// make two different clips (or omitted images) indistinguishable.
class RequestInputEstimate {
  const RequestInputEstimate._(this.tokens, this._video, this._kind);
  final int tokens;
  final Map<String, dynamic>? _video;
  final ProviderKind _kind;

  static Future<RequestInputEstimate> count(
    Map<String, dynamic> body,
    ProviderKind kind,
  ) => Isolate.run(() {
    final wire = RequestHistoryContext.stripSources(body);
    final projection = projectRequestTokens(wire, kind);
    return RequestInputEstimate._(
      projection.tokens,
      projection._hasVideo ? wire : null,
      kind,
    );
  });

  bool get hasVideo => _video != null;

  bool matches(Map<String, dynamic> sent) =>
      const DeepCollectionEquality().equals(_video, sent);

  bool extendsVideo(RequestInputEstimate previous) {
    final current = _video;
    final prefix = previous._video;
    if (current == null || prefix == null || _kind != previous._kind) {
      return false;
    }
    for (final key in ['messages', 'contents', 'input']) {
      final old = prefix[key];
      final next = current[key];
      if (old is! List || next is! List || old.length > next.length) continue;
      // Non-streaming Chat Completions omits stream:false on follow-ups.
      return previous.matches({
        ...current,
        if (!current.containsKey('stream') && prefix['stream'] == false)
          'stream': false,
        key: next.sublist(0, old.length),
      });
    }
    return false;
  }
}

bool _isVideo(Map part) {
  switch (part) {
    case {'type': 'video_url', 'video_url': {'url': String()}}:
    case {'type': 'input_video_reference', 'file_id': String()}:
      return true;
  }
  final file = part['fileData'] ?? part['file_data'];
  final media = part['inlineData'] ?? part['inline_data'] ?? file;
  if (media is! Map) return false;
  final mime = media['mimeType'] ?? media['mime_type'];
  if (mime != null) return mime.toString().startsWith('video/');
  // Non-Vertex Gemini sends YouTube file parts without a MIME type.
  final uri = file is Map ? file['fileUri'] ?? file['file_uri'] : null;
  return uri is String && extractYouTubeUrls(uri).contains(uri);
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
      // Defer possible media to the protocol-aware projection. This bound
      // does not need to parse URLs or distinguish tool data from parts.
      if (value['type'] == 'video_url' ||
          value['type'] == 'input_video_reference' ||
          value.containsKey('fileData') ||
          value.containsKey('file_data') ||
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
  const RequestTokenProjection._(
    this._input,
    this._imageTokens,
    this._hasVideo,
  );
  final bool _hasVideo;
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
  var hasVideo = false;
  // Only protocol items and content blocks can carry media. Function
  // arguments, responses, tool schemas and arbitrary JSON stay intact.
  dynamic countable(dynamic value, {bool toolOutput = false}) {
    if (value is! Map) return value;
    final type = value['type'];
    // Encrypted state is not text tokens. Callers need a provider measurement
    // for a complete native-context count; never tokenize its base64 payload.
    if (type == 'compaction') return '[opaque native context]';
    if (type == 'redacted_thinking') return '[opaque reasoning]';
    final inline = toolOutput
        ? null
        : value['inline_data'] ?? value['inlineData'];
    // Match the context preview's unknown-size visual allowance per clip.
    // Frame sampling is provider-specific, unrelated to container size.
    // Tool result arrays may have image/file blocks, but no video parts.
    final video = !toolOutput && _isVideo(value);
    hasVideo |= video;
    if (video ||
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
    if (toolOutput) return value;
    if (type == 'reasoning') return Map.of(value)..remove('encrypted_content');
    if (type == 'thinking') return Map.of(value)..remove('signature');

    final field = switch (value) {
      {'type': 'function_call_output'} => 'output',
      {'type': 'tool_result' || 'message'} => 'content',
      {'role': String(), 'content': List()} => 'content',
      {'parts': List()} => 'parts',
      _ => null,
    };
    if (field == null || value[field] is! List) return value;
    final result =
        value['role'] == 'tool' ||
        type == 'tool_result' ||
        type == 'function_call_output';
    return {
      ...value,
      field: [
        for (final part in value[field]) countable(part, toolOutput: result),
      ],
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
      if (wire[key] case final value?)
        key: switch (key) {
          'tools' || 'functions' => value,
          _ => value is List ? value.map(countable).toList() : countable(value),
        },
  };
  return RequestTokenProjection._(
    input,
    visualAttachments * estimateImageTokens(kind),
    hasVideo,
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
