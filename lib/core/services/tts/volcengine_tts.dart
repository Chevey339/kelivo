part of 'network_tts.dart';

/// Doubao Speech 2.0 and 3.0 use different hosts, wire protocols and voices.
enum VolcengineTtsModel {
  v3('doubao-seed-tts-3.0', 'https://voice.cn-beijing.volces.com/api/v3', {
    'multi_female_tuanzi_v3_uranus_bigtts': 'tuanzi',
    'multi_male_taocheng_v3_uranus_bigtts': 'xiaotian',
    'multi_male_m191_v3_uranus_bigtts': 'yunzhou',
    'multi_male_marcus_v3_uranus_bigtts': 'marcus',
  }),
  v2('doubao-seed-tts-2.0', 'https://openspeech.bytedance.com/api/v3', {
    'zh_female_vv_uranus_bigtts': 'vivi',
    'zh_female_xiaohe_uranus_bigtts': 'xiaohe',
    'zh_male_m191_uranus_bigtts': 'yunzhou',
    'zh_male_taocheng_uranus_bigtts': 'xiaotian',
    'zh_female_tuanzi_uranus_bigtts': 'tuanzi',
  });

  const VolcengineTtsModel(this.id, this.baseUrl, this.voices);

  final String id;
  final String baseUrl;
  final Map<String, String> voices;
  String get defaultVoiceId => voices.keys.first;

  static VolcengineTtsModel? byId(String? id) =>
      values.where((model) => model.id == id).firstOrNull;

  bool acceptsVoice(String voiceId) {
    final id = voiceId.trim();
    return id.isNotEmpty &&
        id != '.' &&
        id != '..' &&
        !values.any((model) => model != this && model.voices.containsKey(id));
  }

  bool usesDefaultBaseUrl(String value) =>
      value.trim().isEmpty || _matchesTtsEndpoint(value, baseUrl);
}

class VolcengineTtsOptions extends TtsServiceOptions {
  VolcengineTtsOptions({
    super.id,
    required super.enabled,
    required super.name,
    required this.apiKey,
    this.model = VolcengineTtsModel.v3,
    String baseUrl = '',
    String voiceId = '',
  }) : baseUrl = baseUrl.trim().isEmpty ? model.baseUrl : baseUrl.trim(),
       voiceId = voiceId.trim().isEmpty ? model.defaultVoiceId : voiceId.trim(),
       super(kind: NetworkTtsKind.volcengine);

  final String apiKey;
  final VolcengineTtsModel model;
  final String baseUrl;
  final String voiceId;

  static bool validBaseUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasFragment;
  }

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'enabled': enabled,
    'name': name,
    'kind': kind.name,
    'apiKey': apiKey,
    'baseUrl': baseUrl,
    'model': model.id,
    'voiceId': voiceId,
  };
}

Future<NetworkTtsResult> _volcengineSpeech(
  VolcengineTtsOptions opt,
  String text,
  http.Client client,
  FutureOr<bool> Function()? cancelled,
) async {
  if (cancelled != null && await cancelled()) throw _Cancelled();
  if (opt.apiKey.trim().isEmpty ||
      !VolcengineTtsOptions.validBaseUrl(opt.baseUrl) ||
      !opt.model.acceptsVoice(opt.voiceId)) {
    throw const FormatException('Invalid Volcengine TTS configuration.');
  }
  final v3 = opt.model == VolcengineTtsModel.v3;
  final isV2Clone =
      opt.model == VolcengineTtsModel.v2 && opt.voiceId.startsWith('S_');
  final base = Uri.parse(opt.baseUrl);
  final path = base.pathSegments.toList();
  if (path.isNotEmpty && path.last.isEmpty) path.removeLast();
  final uri = base.replace(
    pathSegments: [
      ...path,
      if (v3) ...[
        'text-to-speech',
        opt.voiceId,
        'streaming',
      ] else ...[
        'tts',
        'unidirectional',
      ],
    ],
  );
  const output = {'format': 'mp3', 'sample_rate': 24000};
  final abort = Completer<void>();
  final request = http.AbortableRequest('POST', uri, abortTrigger: abort.future)
    ..followRedirects = false
    ..headers.addAll({
      'Content-Type': 'application/json',
      'X-Api-Key': opt.apiKey.trim(),
      if (v3)
        'X-Request-Id': const Uuid().v4()
      else ...{
        'X-Api-Request-Id': const Uuid().v4(),
        'X-Api-Resource-Id': isV2Clone ? 'seed-icl-2.0' : 'seed-tts-2.0',
      },
    })
    ..body = jsonEncode({
      if (v3) ...{
        'model_id': opt.model.id,
        'text': text,
        'output_format': output,
      } else
        'req_params': {
          'speaker': opt.voiceId,
          if (isV2Clone) 'model': 'seed-tts-2.0-standard',
          'text': text,
          'audio_params': output,
        },
    });
  StreamIterator<String>? lines;
  try {
    final response = await _waitWithCancellation(
      client.send(request).timeout(const Duration(seconds: 30)),
      cancelled,
    );
    if (response.statusCode != 200) {
      await _cancelResponseStream(response.stream);
      throw TtsHttpException(
        response,
        'Volcengine TTS failed (HTTP ${response.statusCode}).',
      );
    }
    // Bound even an unterminated JSON line from a misconfigured gateway.
    // Normal playback requests contain at most 220 characters.
    var remaining = 16 * 1024 * 1024;
    lines = StreamIterator(
      response.stream
          .map((chunk) {
            remaining -= chunk.length;
            if (remaining < 0) {
              throw const HttpException('Volcengine TTS response too large.');
            }
            return chunk;
          })
          .transform(utf8.decoder)
          .transform(const LineSplitter()),
    );
    return await _waitWithCancellation(
      _readVolcengineAudio(
        lines,
        opt.model,
      ).timeout(const Duration(seconds: 120)),
      cancelled,
    );
  } on http.RequestAbortedException {
    throw _Cancelled();
  } on http.ClientException {
    // ClientException can include the full gateway URL, including credentials.
    throw const TtsHttpException.connection(
      'Volcengine TTS connection failed.',
    );
  } on FormatException {
    // JSON/base64 decoder errors may contain private response text.
    throw const FormatException('Invalid Volcengine TTS response.');
  } finally {
    abort.complete();
    await lines?.cancel();
  }
}

Future<NetworkTtsResult> _readVolcengineAudio(
  StreamIterator<String> lines,
  VolcengineTtsModel model,
) async {
  final audio = BytesBuilder(copy: false);
  NetworkTtsResult finish() {
    if (audio.isEmpty) throw const FormatException();
    return NetworkTtsResult(bytes: audio.takeBytes(), mime: 'audio/mpeg');
  }

  while (await lines.moveNext()) {
    final line = lines.current;
    if (line.trim().isEmpty) continue;
    final event = jsonDecode(line);
    if (event is! Map<String, dynamic>) throw const FormatException();
    final Object? data;
    if (model == VolcengineTtsModel.v3) {
      switch (event['event']) {
        case 'ready':
        case 'alignment':
          continue;
        case 'audio':
          data = event['audio'];
        case 'final':
          if (event['reason'] != 'TTS_STREAM_FINAL_REASON_CLOSED') {
            throw const HttpException('Volcengine TTS ended unexpectedly.');
          }
          return finish();
        case 'error':
          throw const HttpException('Volcengine TTS synthesis failed.');
        default:
          throw const FormatException();
      }
    } else {
      final code = event['code'];
      if (code is! int) throw const FormatException();
      if (code == 0) {
        data = event['data'];
        if (data == null && event['sentence'] != null) continue;
      } else if (code == 20000000) {
        return finish();
      } else {
        throw HttpException('Volcengine TTS failed (code $code).');
      }
    }
    if (data is! String || data.isEmpty) throw const FormatException();
    audio.add(base64Decode(data));
  }
  throw const HttpException('Incomplete Volcengine TTS stream.');
}
