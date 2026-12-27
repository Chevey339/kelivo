import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;

import '../../../../../utils/sandbox_path_resolver.dart';
import '../../../../models/image_context.dart';
import '../../../../models/model_spec.dart';
import '../../../../models/provider_oauth.dart';
import '../../../../models/request_budget.dart';
import '../../../../providers/settings_provider.dart';
import '../../../../utils/multimodal_input_utils.dart';
import '../../../auth/codex_request.dart';
import '../../../model_spec/model_spec_resolver.dart';
import '../../../network/dio_http_client.dart';
import '../../../network/inline_response.dart';
import '../../../network/provider_http_exception.dart';
import '../../chat_api_helpers.dart';
import '../../request_image_context.dart';
import '../../request_token_estimate.dart';
import '../../request_tool_declarations.dart';
import 'responses_input.dart';

Future<(http.Request, RequestToolDeclarations?)> prepareOpenAIRequest(
  http.Request request,
  Map<String, dynamic> body,
  ProviderConfig config,
  ResponsesMediaInput? media,
) async {
  final prepared = await RequestImageContext.prepareBody(body);
  if (config.useResponseApi == true) {
    prepareResponsesInput(
      prepared,
      config,
      overrides: media?.overrides ?? const {},
    );
  }
  if (media != null && media._inlineBytes > 0) {
    if (config.oauthProvider == OAuthProvider.chatgpt) {
      return (CodexMediaRequest(request, prepared), null);
    }
    // Avoid a second full-size JSON string alongside the inline recordings.
    request.bodyBytes = JsonUtf8Encoder().convert(prepared);
    media._tokenProjection = projectRequestTokens(
      prepared,
      ProviderKind.openai,
    );
  } else {
    request.body = jsonEncode(prepared);
  }
  // Projecting instructions into input changes the serialized byte count.
  if (!config.isOAuth && config.useResponseApi == true) {
    RequestImageContext.current?.validateBodyBytes(request.bodyBytes.length);
  }
  // SuperGrok can report additional tools at completion. Only consider names
  // still advertised after the last history, image and permission filters.
  final grokTools = config.oauthProvider == OAuthProvider.grok
      ? RequestToolDeclarations.current ??
            (RequestToolDeclarations()..record(prepared))
      : null;
  return (request, grokTools);
}

const responsesVideoTool = {'type': 'video_read', 'execution': 'server'};

/// One budget for the entire Responses input, including replayed user turns.
/// Only public API requests can offload larger recordings to the Files API.
class ResponsesMediaInput {
  ResponsesMediaInput({this.files, this.overrides = const {}, this.tools})
    : _compacting = false;

  // Compaction also prepares durable copies of user turns. A raw recording
  // or a temporary file ID must not be baked into that history.
  ResponsesMediaInput.forCompaction()
    : files = null,
      tools = null,
      overrides = const {},
      _compacting = true;

  final bool _compacting;

  /// Check new attachments before ChatApiService filters history. Earlier
  /// turns may have used another model and must not block a text follow-up.
  static void validateLatest(
    ProviderConfig config,
    ModelSpec spec,
    List<Map<String, dynamic>> messages,
    List<String>? paths,
  ) {
    if ((spec.supportsAudioInput && spec.supportsVideoInput) ||
        !ResponsesMediaSupport.isAstra(spec.upstreamId)) {
      return;
    }
    final index = lastUserInputIndex(messages);
    for (final ref in supplementalMediaRefs(
      internalRaw: index < 0
          ? null
          : messages[index][multimodalInternalMediaPathsKey],
      userPaths: paths,
      includeUserPaths: true,
    )) {
      final mime = mimeForInternalMediaRef(ref);
      final video = isVideoMime(mime);
      if (!(video && !spec.supportsVideoInput ||
          isAudioMime(mime) && !spec.supportsAudioInput)) {
        continue;
      }
      final support = ResponsesMediaSupport.resolve(config, spec.upstreamId);
      _requireSupport(support, video);
      throw UnsupportedError(
        'Enable ${video ? 'video' : 'audio'} input for this model before attaching a clip.',
      );
    }
  }

  static void _requireSupport(ResponsesMediaSupport support, bool video) {
    if (video && support != ResponsesMediaSupport.audioAndVideo) {
      throw UnsupportedError(
        'This connection does not support video_read. Use GPT-6.3 Astra with an OpenAI API key.',
      );
    }
    if (support == ResponsesMediaSupport.none) {
      throw UnsupportedError(
        'Responses audio input requires GPT-6.3 Astra with OpenAI, ChatGPT or a compatible HTTPS provider.',
      );
    }
  }

  final List<Map<String, dynamic>>? tools;
  final ResponsesFiles? files;
  final Map<String, dynamic> overrides;
  int _inlineBytes = 0;
  bool hasVideo = false;
  bool get hasMedia => _inlineBytes > 0 || files?.used == true;
  RequestTokenProjection? _tokenProjection;
  RequestTokenProjection? get tokenProjection => _tokenProjection;

  // OpenAI handles a hosted video entirely on the server. It rejects any
  // tool requiring a client handoff, including ordinary function tools.
  // Check the same projected view_image declaration that reaches the wire.
  void _checkVideoTools() {
    if (overrides['conversation'] != null) {
      throw UnsupportedError('Video input cannot use the Conversations API.');
    }
    final choice = overrides['tool_choice'];
    if (choice != null &&
        choice != 'auto' &&
        choice != 'required' &&
        !(choice is Map && choice['type'] == 'video_read')) {
      throw UnsupportedError('Video input requires the video_read tool.');
    }
    final customTools = overrides['tools'];
    final selected = customTools is List
        ? customTools
              .whereType<Map>()
              .map((tool) => tool.cast<String, dynamic>())
              .toList()
        : tools ?? const <Map<String, dynamic>>[];
    for (final tool in RequestImageContext.toolsForRequest(
      selected,
      imageContext: RequestImageContext.current,
    )) {
      if (tool['type'] == 'video_read' && tool['execution'] == 'server') {
        continue;
      }
      if (const {
        'web_search',
        'web_search_preview',
        'file_search',
        'code_interpreter',
        'image_generation',
      }.contains(tool['type'])) {
        continue;
      }
      final function = tool['function'];
      final name =
          (function is Map ? function['name'] : tool['name']) ?? tool['type'];
      throw UnsupportedError(
        'OpenAI server video cannot run with "$name". Disable client tools or use a separate chat for video.',
      );
    }
  }

  /// Custom tools replace the default list, including the video declaration.
  void restoreVideoTool(Map<String, dynamic> body) {
    if (!hasVideo || !overrides.containsKey('tools')) return;
    final tools = body['tools'];
    body['tools'] = [
      if (tools is List)
        for (final tool in tools)
          if (tool is! Map || tool['type'] != 'video_read') tool,
      responsesVideoTool,
    ];
  }

  static const _inlineLimit = 50 * RequestBudget.mib;
  static const _preferUploadAfter = 4 * RequestBudget.mib;

  Future<Map<String, dynamic>> build({
    required ResponsesMediaSupport support,
    required String upstreamId,
    required String uri,
    required String mime,
    required bool video,
  }) async {
    if (_compacting) {
      return {
        'type': 'input_text',
        'text':
            '[${video ? 'Video' : 'Audio'} attachment omitted during context compaction.]',
      };
    }
    _requireSupport(support, video);
    if (overrides.containsKey('input') ||
        (overrides.containsKey('model') && overrides['model'] != upstreamId)) {
      throw UnsupportedError(
        'Remove the custom input or model override before sending audio or video.',
      );
    }
    final inline = uri.startsWith('data:');
    final String? path = inline ? null : SandboxPathResolver.resolveForIo(uri);
    if ((!inline && path == null) || (video && inline)) {
      throw UnsupportedError(
        'Select a local ${video ? 'video' : 'audio'} file.',
      );
    }
    final file = path == null ? null : File(path);
    final stat = await file?.stat();
    if (stat != null &&
        (stat.type != FileSystemEntityType.file || stat.size <= 0)) {
      throw FileSystemException(
        'Missing or empty attachment',
        p.basename(path!),
      );
    }
    final type = mime.split(';').first.trim().toLowerCase();
    if (video) {
      if (stat!.size > 512 * RequestBudget.mib) {
        throw UnsupportedError('OpenAI video uploads cannot exceed 512 MB.');
      }
      if (!hasVideo) _checkVideoTools();
      final id = await _upload(file!, stat, type);
      hasVideo = true;
      return {
        'type': 'input_video_reference',
        'execution': 'server',
        'file_id': id,
      };
    }

    final wireMime = switch (type) {
      'audio/wav' || 'audio/x-wav' || 'audio/wave' => 'audio/wav',
      'audio/mpeg' || 'audio/mp3' => 'audio/mpeg',
      'audio/mp4' || 'audio/m4a' || 'audio/x-m4a' => 'audio/mp4',
      'audio/ogg' || 'audio/webm' => type,
      _ => throw UnsupportedError(
        'Unsupported Responses audio format $type. Use WAV, MP3, M4A or OGG.',
      ),
    };
    final prefix = 'data:$wireMime;base64,';
    final String data;
    if (inline) {
      final marker = uri.indexOf(';base64,');
      if (marker < 0 || marker + 8 == uri.length) {
        throw const FormatException('Expected base64 audio data.');
      }
      _reserve(prefix.length + uri.length - marker - 8);
      data = uri.startsWith(prefix)
          ? uri
          : '$prefix${uri.substring(marker + 8)}';
    } else {
      final size = stat!.size;
      if (size > 100 * RequestBudget.mib) {
        throw UnsupportedError('OpenAI audio uploads cannot exceed 100 MiB.');
      }
      final length = prefix.length + ImageContextPlanner.base64Bytes(size);
      if (support == ResponsesMediaSupport.audioAndVideo &&
          files != null &&
          _inlineBytes + length > _preferUploadAfter) {
        return {
          'type': 'input_audio',
          'file_id': await _upload(file!, stat, wireMime),
        };
      }
      _reserve(length);
      final buffer = StringBuffer(prefix);
      await file!
          .openRead(0, size)
          .transform(base64.encoder)
          .forEach(buffer.write);
      if (buffer.length != length) {
        throw FileSystemException('Audio attachment changed while reading');
      }
      data = buffer.toString();
    }
    return {'type': 'input_audio', 'audio_url': data};
  }

  void _reserve(int bytes) {
    if (_inlineBytes + bytes > _inlineLimit) {
      throw UnsupportedError(
        'Inline audio exceeds 50 MiB including base64 and earlier recordings. '
        'Use shorter clips or start a new conversation.',
      );
    }
    _inlineBytes += bytes;
  }

  Future<String> _upload(File file, FileStat stat, String mime) {
    final uploader = files;
    if (uploader == null) {
      throw UnsupportedError('Video input requires the OpenAI Files API.');
    }
    return uploader.upload(file, stat, mime);
  }
}

/// Only completed file IDs are cached, never the content or credentials.
/// Expiration is enforced by OpenAI even if the app exits during a request.
class ResponsesFiles {
  ResponsesFiles(
    this.client,
    this.headers,
    this.providerId,
    this.conversationId,
  );

  final http.Client client;
  final Map<String, String> headers;
  final String providerId;
  final String? conversationId;
  static const _expiry = Duration(hours: 1);
  static final _cache = <String, ({String id, DateTime expires})>{};
  final _used = <String>{};
  bool get used => _used.isNotEmpty;

  Future<String> upload(File file, FileStat stat, String mime) async {
    final key = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              providerId,
              conversationId,
              headers['authorization'],
              headers['openai-organization'],
              headers['openai-project'],
              file.path,
              stat.size,
              stat.modified.microsecondsSinceEpoch,
              mime,
            ]),
          ),
        )
        .toString();
    final now = DateTime.now();
    _cache.removeWhere((_, value) => !value.expires.isAfter(now));
    final scoped = conversationId?.isNotEmpty == true;
    final cached = scoped ? _cache[key] : null;
    if (cached != null) {
      _used.add(cached.id);
      return cached.id;
    }

    final request =
        StreamingMultipartRequest(
            'POST',
            Uri.https('api.openai.com', '/v1/files'),
          )
          ..followRedirects = false
          ..headers.addAll({
            for (final name in [
              'authorization',
              'openai-project',
              'openai-organization',
            ])
              if (headers[name] case final value?) name: value,
          })
          ..fields.addAll({
            'purpose': 'user_data',
            'expires_after[anchor]': 'created_at',
            'expires_after[seconds]': _expiry.inSeconds.toString(),
          })
          ..files.add(
            http.MultipartFile(
              'file',
              file.openRead(0, stat.size),
              stat.size,
              filename: p.basename(file.path),
              contentType: MediaType.parse(mime),
            ),
          );
    final response = await client.send(request);
    final dynamic result;
    try {
      final body = await utf8.decoder
          .bind(boundedInlineResponse(response.stream, maxBytes: 256 * 1024))
          .join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ProviderHttpException(response, body);
      }
      result = jsonDecode(body);
    } on FormatException {
      throw const HttpException('Invalid OpenAI file upload response.');
    }
    if (result is! Map ||
        result['id'] is! String ||
        (result['id'] as String).trim().isEmpty ||
        result['status'] == 'error') {
      throw const HttpException('OpenAI did not return a usable file ID.');
    }
    final id = result['id'] as String;
    _used.add(id);
    if (!scoped) return id;
    final expires = result['expires_at'] is int
        ? DateTime.fromMillisecondsSinceEpoch(result['expires_at'] * 1000)
        : now.add(_expiry);
    if (_cache.length >= 128) _cache.remove(_cache.keys.first);
    _cache[key] = (
      id: id,
      expires: expires.subtract(const Duration(minutes: 1)),
    );
    return id;
  }

  void discardRejected(String error) {
    if (!used) return;
    _cache.removeWhere(
      (_, value) =>
          _used.contains(value.id) &&
          (error.contains(value.id) ||
              error.contains('file_not_found') ||
              error.contains('file_expired')),
    );
  }
}
