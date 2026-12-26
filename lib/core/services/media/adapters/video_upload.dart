import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../../utils/sandbox_path_resolver.dart';
import '../../network/dio_http_client.dart';
import '../../api/chat_api_helpers.dart' show mimeFromPath;
import '../media_adapter.dart';
import '../media_request.dart';

Future<http.MultipartFile> _referenceFile(MediaReference ref) async {
  final path = SandboxPathResolver.resolveForIo(ref.path);
  if (path == null || ref.isVideoLink) {
    throw const MediaFailure(
      MediaFailureKind.parameters,
      'Reference unavailable',
    );
  }
  final ext = p.extension(path).toLowerCase();
  return http.MultipartFile.fromPath(
    'file',
    path,
    filename: '${const Uuid().v4()}$ext',
    contentType: MediaType.parse(mimeFromPath(path)),
  );
}

/// Keep upload POSTs separate from billable generation and use a streaming
/// multipart body so Dio never buffers the clip.
Future<String> miniMaxReferenceUrl(
  MediaContext context,
  String modelId,
  MediaReference ref,
) => context.uploadReference(ref, () async {
  final request =
      StreamingMultipartRequest('POST', context.endpoint('/v1/files/upload'))
        ..headers.addAll(context.headers(modelId, json: false))
        ..fields['purpose'] = 'video_generation_input'
        ..files.add(await _referenceFile(ref));
  final result = await readMediaJson(
    await context.send(request, submission: false),
  );
  if (result['base_resp'] case {'status_code': final int code} when code != 0) {
    throw mediaResponseFailure(result['base_resp']);
  }
  if (result['file'] case {
    'file_id': final id,
  } when id is int || id is String && id.isNotEmpty) {
    return 'mm_file://$id';
  }
  throw const MediaFailure(
    MediaFailureKind.invalidResponse,
    'Missing uploaded file ID',
  );
});

Future<String> dashScopeReferenceUrl(
  MediaContext context,
  String api,
  String model,
  Map<String, String> headers,
  MediaReference ref,
) => context.uploadReference(ref, () async {
  const invalid = MediaFailure(
    MediaFailureKind.invalidResponse,
    'Invalid OSS upload policy',
  );
  final policy = await context.jsonRequest(
    'GET',
    context.endpoint(
      'uploads?action=getPolicy&model=${Uri.encodeQueryComponent(model)}',
      base: api,
    ),
    headers: headers,
    submission: false,
  );
  final data = policy['data'];
  String field(String name) {
    if (data is Map &&
        data[name] is String &&
        (data[name] as String).isNotEmpty) {
      return data[name] as String;
    }
    throw invalid;
  }

  final host = Uri.tryParse(field('upload_host'));
  if (host == null ||
      host.scheme != 'https' ||
      host.userInfo.isNotEmpty ||
      !host.host.endsWith('.aliyuncs.com')) {
    throw invalid;
  }
  final file = await _referenceFile(ref);
  final key = "${field('upload_dir')}/${file.filename}";
  // OSS gets its scoped policy only, never the model API key or custom headers.
  final request = StreamingMultipartRequest('POST', host)
    ..fields.addAll({
      'OSSAccessKeyId': field('oss_access_key_id'),
      'policy': field('policy'),
      'Signature': field('signature'),
      'key': key,
      'x-oss-object-acl': field('x_oss_object_acl'),
      'x-oss-forbid-overwrite': field('x_oss_forbid_overwrite'),
      'success_action_status': '200',
    })
    ..files.add(file);
  final response = await context.send(request, submission: false);
  await response.stream.drain<void>();
  return 'oss://$key';
});
