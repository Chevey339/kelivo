import '../../database/app_database.dart' show GenerationItemRow;
import '../../models/media_creation.dart';
import '../../models/media_pricing.dart';
import '../api/providers/google/google_decoder.dart'
    show googleUsageFromMetadata;
import 'media_request.dart';

typedef _OutputMeasure = ({
  MediaMode? mode,
  int? width,
  int? height,
  int? durationMs,
});

/// Captures only metering facts for a single generation, including its polls.
class MediaUsageMeter {
  MediaUsageMeter({this.inputMegapixels});

  final double? inputMegapixels;
  final Map<String, int> _tokens = {};
  final Map<String, Object> _attributes = {};
  double? _reportedUsd, _requestedSeconds;
  (int, int)? _size;

  bool dispatched = false;
  List<_OutputMeasure>? _providerOutputs;

  static _OutputMeasure _measure(MediaResult result) => (
    mode: result.mode,
    width: result.width,
    height: result.height,
    durationMs: result.durationMs,
  );

  /// Some adapters return more files than the gallery requested. Keep only
  /// their dimensions here so billing counts the outputs the provider served.
  void observeOutput(List<MediaResult> results) {
    _providerOutputs = results.map(_measure).toList(growable: false);
  }

  void observeRequest(Map? body) {
    dispatched = true;
    if (body == null) return;
    for (final source in [
      body,
      body['parameters'],
      body['input'],
      body['config'],
      body['response_format'],
      if (body['generationConfig'] case {'imageConfig': final Map config})
        config,
    ]) {
      if (source is! Map) continue;
      for (final key in [
        'resolution',
        'quality',
        'mode',
        'style',
        'generate_audio',
        'voice_control',
        'service_tier',
      ]) {
        final value = source[key];
        if (value is bool ||
            value is String && RegExp(r'^[\w.-]{1,32}$').hasMatch(value)) {
          _attributes[key] = value as Object;
        }
      }
      final sizeName =
          source['imageSize'] ?? source['image_size'] ?? source['size'];
      if (sizeName is String &&
          RegExp(r'^\d+(\.\d+)?[kKpP]$').hasMatch(sizeName)) {
        _attributes.putIfAbsent('resolution', () => sizeName);
      }
      final audio = source['generateAudio'];
      if (audio is bool) _attributes['generate_audio'] = audio;
      if (source['video_url'] != null ||
          source['input_video'] == true ||
          source['video'] is Map) {
        _attributes['input_video'] = true;
      }
      final rawDuration =
          source['seconds'] ?? source['duration'] ?? source['durationSeconds'];
      final duration = num.tryParse(
        '$rawDuration'.replaceFirst(RegExp(r's$'), ''),
      );
      if (duration != null && duration.isFinite && duration > 0) {
        _requestedSeconds = duration.toDouble();
      }
      final size = RegExp(
        r'^(\d{1,5})[x*](\d{1,5})$',
      ).firstMatch('${source['size']}');
      if (size != null) _size = (int.parse(size[1]!), int.parse(size[2]!));
    }
  }

  void observeResponse(Map data, {bool openRouter = false}) {
    if (data['usageMetadata'] case final Map metadata) {
      _observeGoogle(metadata);
      return;
    }
    final nested = data['data'];
    final value = data['usage'] ?? (nested is Map ? nested['usage'] : null);
    if (value is! Map) return;
    if (value.containsKey('total_input_tokens') ||
        value.containsKey('total_output_tokens') ||
        value.containsKey('total_thought_tokens') ||
        value.containsKey('total_tool_use_tokens')) {
      // Interactions names the same Google usage counters differently.
      _observeGoogle({
        'promptTokenCount': value['total_input_tokens'],
        'toolUsePromptTokenCount': value['total_tool_use_tokens'],
        'candidatesTokenCount': value['total_output_tokens'],
        'thoughtsTokenCount': value['total_thought_tokens'],
        'cachedContentTokenCount': value['total_cached_tokens'],
        'totalTokenCount': value['total_tokens'],
        'promptTokensDetails': value['input_tokens_by_modality'],
        'toolUsePromptTokensDetails': value['tool_use_tokens_by_modality'],
        'candidatesTokensDetails': value['output_tokens_by_modality'],
        'cacheTokensDetails': value['cached_tokens_by_modality'],
      });
      return;
    }
    _read('input', value['input_tokens'] ?? value['prompt_tokens']);
    _read('output', value['output_tokens'] ?? value['completion_tokens']);
    _read('total', value['total_tokens']);
    final input =
        value['input_tokens_details'] ?? value['prompt_tokens_details'];
    if (input is Map) {
      _read('image.input', input['image_tokens']);
      _read('text.input', input['text_tokens']);
      _read('cached', input['cached_tokens']);
      if (input['cached_tokens_details'] case final Map cached) {
        _read('text.input.cached', cached['text_tokens']);
        _read('image.input.cached', cached['image_tokens']);
      }
    }
    final output =
        value['output_tokens_details'] ?? value['completion_tokens_details'];
    if (output is Map) {
      _read('image.output', output['image_tokens']);
      _read('text.output', output['text_tokens']);
      _read('reasoning', output['reasoning_tokens']);
    }
    final cost = value['cost'];
    if (openRouter && cost is num && cost.isFinite && cost >= 0) {
      _reportedUsd = cost.toDouble();
    }
  }

  void _read(String key, Object? amount) {
    if (amount is int && amount >= 0) _tokens[key] = amount;
  }

  void _observeGoogle(Map metadata) {
    final usage = googleUsageFromMetadata(
      metadata,
    ).withInferredSplit().toJson();
    _read('input', usage['promptTokens']);
    _read('output', usage['completionTokens']);
    _read('reasoning', usage['reasoningTokens']);
    _read('cached', usage['cachedTokens']);
    _read('total', usage['totalTokens']);
    final split = <String, int>{};
    for (final (side, parts) in [
      ('input', metadata['promptTokensDetails']),
      if (metadata['promptTokensDetails'] is List)
        ('input', metadata['toolUsePromptTokensDetails']),
      ('output', metadata['candidatesTokensDetails']),
      ('input.cached', metadata['cacheTokensDetails']),
    ]) {
      if (parts is! List) continue;
      for (final part in parts.whereType<Map>()) {
        final name = part['modality']?.toString().toLowerCase();
        final count = part['tokenCount'] ?? part['tokens'];
        if (const {'text', 'image', 'video'}.contains(name) &&
            count is int &&
            count >= 0) {
          final key = '$name.$side';
          split[key] = (split[key] ?? 0) + count;
        }
      }
    }
    if (metadata['toolUsePromptTokenCount'] case final int extra
        when extra > 0 &&
            metadata['toolUsePromptTokensDetails'] == null &&
            split.containsKey('text.input')) {
      split['text.input'] = split['text.input']! + extra;
    }
    if (usage['reasoningTokens'] case final int thoughts when thoughts > 0) {
      split['text.output'] = (split['text.output'] ?? 0) + thoughts;
    }
    _tokens.addAll(split);
  }

  MediaUsage finish(
    MediaRequest request,
    List<MediaResult> results,
    Map<int, GenerationItemRow> saved,
  ) {
    return _finish(request, _providerOutputs ?? results.map(_measure), saved);
  }

  MediaUsage failed(MediaRequest request) =>
      _finish(request, const [], const {});

  MediaUsage recovered(
    MediaRequest request,
    Iterable<GenerationItemRow> items,
  ) => _finish(
    request,
    items.map(
      (item) => (
        mode: item.mode,
        width: item.width,
        height: item.height,
        durationMs: item.durationMs,
      ),
    ),
    const {},
  );

  MediaUsage _finish(
    MediaRequest request,
    Iterable<_OutputMeasure> results,
    Map<int, GenerationItemRow> saved,
  ) {
    var count = 0;
    double seconds = 0, pixels = 0;
    var durationKnown = true, pixelsKnown = true;
    final requestedSeconds =
        _requestedSeconds ?? request.durationSec?.toDouble();
    for (final (index, result) in results.indexed) {
      if ((result.mode ?? request.mode) != request.mode) continue;
      count++;
      final item = saved[index];
      final ms = result.durationMs ?? item?.durationMs;
      if (ms != null && ms > 0) {
        seconds += ms / 1000;
      } else if (requestedSeconds != null && requestedSeconds > 0) {
        seconds += requestedSeconds;
      } else {
        durationKnown = false;
      }
      final width = item?.width ?? result.width ?? _size?.$1;
      final height = item?.height ?? result.height ?? _size?.$2;
      if (width != null && height != null && width > 0 && height > 0) {
        pixels += width * height;
      } else {
        pixelsKnown = false;
      }
    }
    final megapixels =
        request.mode == MediaMode.image && pixelsKnown && count > 0
        ? pixels / 1000000
        : null;
    return MediaUsage(
      mode: request.mode,
      count: count,
      seconds: request.mode == MediaMode.video && durationKnown && count > 0
          ? seconds
          : null,
      megapixels: megapixels,
      inputImages: request.inputImages.length,
      inputMegapixels: inputMegapixels,
      attributes: {
        if (request.resolution != null) 'resolution': request.resolution!,
        'input_images': request.inputImages.length,
        'input_video': request.inputVideos.isNotEmpty,
        'mode': request.inputVideos.isNotEmpty
            ? 'video-to-video'
            : request.inputImages.isEmpty
            ? 'text-to-${request.mode.name}'
            : 'image-to-${request.mode.name}',
        if (megapixels != null) 'megapixels': megapixels / count,
        ..._attributes,
      },
      tokens: Map.unmodifiable(_tokens),
      reportedUsd: _reportedUsd,
    );
  }
}
