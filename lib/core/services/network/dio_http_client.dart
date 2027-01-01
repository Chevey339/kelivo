import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:http/http.dart' as http;
import 'package:socks5_proxy/socks_client.dart' as socks;

import '../logging/log_redactor.dart';
import 'provider_http_exception.dart';
import 'request_logger.dart';
import 'media_http_log.dart';

Future<InternetAddress?> _resolveProxyAddress(String host) async {
  final parsed = InternetAddress.tryParse(host);
  if (parsed != null) return parsed;
  try {
    final list = await InternetAddress.lookup(host);
    return list.isNotEmpty ? list.first : null;
  } catch (_) {
    return null;
  }
}

Future<Uint8List> _readLimited(Stream<List<int>> stream, int maxBytes) async {
  final out = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (out.length >= maxBytes) continue;
    final remaining = maxBytes - out.length;
    if (chunk.length <= remaining) {
      out.add(chunk);
    } else if (remaining > 0) {
      out.add(chunk.sublist(0, remaining));
    }
  }
  return out.takeBytes();
}

ConnectionTask<Socket> _directConnection(Uri uri, SecurityContext? context) {
  if (uri.scheme == 'https') {
    final Future<SecureSocket> socket = SecureSocket.connect(
      uri.host,
      uri.port,
      context: context,
    );
    return ConnectionTask.fromSocket(
      socket,
      () async => (await socket).close(),
    );
  }
  final Future<Socket> socket = Socket.connect(uri.host, uri.port);
  return ConnectionTask.fromSocket(socket, () async => (await socket).close());
}

class NetworkProxyConfig {
  final bool enabled;
  final String type;
  final String host;
  final int port;
  final String? username;
  final String? password;

  const NetworkProxyConfig({
    required this.enabled,
    this.type = 'http',
    required this.host,
    required this.port,
    this.username,
    this.password,
  });

  bool get isValid => enabled && host.trim().isNotEmpty && port > 0;
}

/// Bodies past this are file uploads; the log records their size only.
const int _loggedBodyLimit = 4 * 1024 * 1024;

/// Retains the transport type so callers can classify failures without parsing
/// or displaying a string that may contain request credentials.
class TransportClientException extends http.ClientException {
  TransportClientException(this.cause, Uri uri) : super(cause.toString(), uri);

  final Object cause;
}

enum HttpLogMode { standard, media, disabled }

/// For large file transfers. The adapter owns demand for the file stream,
/// and the logger never consumes or decodes the multipart payload.
class StreamingMultipartRequest extends http.MultipartRequest {
  StreamingMultipartRequest(super.method, super.url);
}

class DioHttpClient extends http.BaseClient {
  DioHttpClient({
    this._proxy,
    CancelToken? cancelToken,
    Duration? timeout,
    this.logMode = HttpLogMode.standard,
    this.onRequestDispatched,
    HttpClientAdapter? adapter,
    SecurityContext? Function()? securityContext,
  }) : _cancelToken = cancelToken ?? CancelToken(),
       _options = BaseOptions(
         connectTimeout: timeout,
         sendTimeout: timeout,
         receiveTimeout: timeout,
         validateStatus: (_) => true,
       ) {
    _adapter =
        adapter ??
        IOHttpClientAdapter(
          createHttpClient: () {
            final context = securityContext?.call();
            final client = HttpClient(context: context);
            client.connectionTimeout = null;
            client.idleTimeout = const Duration(days: 3650);
            if (_proxy?.isValid == true) {
              final p = _proxy!;
              if (p.type == 'socks5') {
                Future<InternetAddress?>? proxyAddrFuture;
                client.connectionFactory = (uri, proxyHost, proxyPort) async {
                  proxyAddrFuture ??= _resolveProxyAddress(p.host);
                  final proxyAddr = await proxyAddrFuture;
                  if (proxyAddr == null) {
                    return _directConnection(uri, context);
                  }

                  final proxies = <socks.ProxySettings>[
                    socks.ProxySettings(
                      proxyAddr,
                      p.port,
                      username: p.username,
                      password: p.password,
                    ),
                  ];

                  final socket = socks.SocksTCPClient.connect(
                    proxies,
                    InternetAddress(uri.host, type: InternetAddressType.unix),
                    uri.port,
                  );

                  if (uri.scheme == 'https') {
                    final Future<SecureSocket> secureSocket;
                    return ConnectionTask.fromSocket(
                      secureSocket = (await socket).secure(
                        uri.host,
                        context: context,
                      ),
                      () async => (await secureSocket).close(),
                    );
                  }

                  return ConnectionTask.fromSocket(
                    socket,
                    () async => (await socket).close(),
                  );
                };
              } else {
                client.findProxy = (_) => 'PROXY ${p.host}:${p.port}';
                if (p.username != null && p.username!.trim().isNotEmpty) {
                  client.addProxyCredentials(
                    p.host,
                    p.port,
                    '',
                    HttpClientBasicCredentials(p.username!, p.password ?? ''),
                  );
                }
              }
            }
            return client;
          },
        );
  }

  final HttpLogMode logMode;
  final void Function(http.BaseRequest)? onRequestDispatched;
  final BaseOptions _options;
  late final HttpClientAdapter _adapter;
  final NetworkProxyConfig? _proxy;
  final CancelToken _cancelToken;

  @override
  void close() {
    // Closing a per-round client must not cancel the conversation's shared
    // token: a tool continuation can still use it for its next request.
    _adapter.close();
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final reqId = RequestLogger.nextRequestId();
    final uri = request.url;
    final method = request.method.toUpperCase();

    final logged = logMode != HttpLogMode.disabled && RequestLogger.enabled;
    final media = logMode == HttpLogMode.media;
    String errorText(Object error) => media
        ? MediaHttpLog.text(error.toString())
        : LogRedactor.redactText(error.toString());
    String headerText(Map<String, String> headers) =>
        RequestLogger.encodeObject(
          media
              ? MediaHttpLog.headers(headers)
              : LogRedactor.redactHeaders(headers),
        );
    if (logged) {
      if (media) MediaHttpLog.started(request, reqId);
      final address = media
          ? MediaHttpLog.url(uri)
          : LogRedactor.redactUrl(uri.toString());
      RequestLogger.logLine('[REQ $reqId] $method $address');
    }
    // A body that cannot be read (a file upload whose file went away) must
    // fail as such, not go out empty and come back as the server's 400.
    final Uint8List bodyBytes;
    Stream<Uint8List>? upload;
    try {
      final body = request.finalize();
      if (request is StreamingMultipartRequest) {
        upload = body.map(
          (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
        );
        bodyBytes = Uint8List(0);
      } else {
        bodyBytes = await body.toBytes();
      }
    } catch (error) {
      if (logged) {
        RequestLogger.logLine(
          '[RES $reqId] error=${RequestLogger.escape(errorText(error))}',
        );
      }
      rethrow;
    }

    final reqHeaders = Map<String, String>.from(request.headers);
    if (!reqHeaders.keys.any((key) => key.toLowerCase() == 'user-agent')) {
      reqHeaders['User-Agent'] = 'Kelivo';
    }

    if (logged && RequestLogger.enabled) {
      if (reqHeaders.isNotEmpty) {
        RequestLogger.logLine('[REQ $reqId] headers=${headerText(reqHeaders)}');
      }
      if (upload != null) {
        RequestLogger.logLine(
          '[REQ $reqId] body=<${request.contentLength} bytes, streamed>',
        );
      } else if (media && bodyBytes.isNotEmpty) {
        final description = MediaHttpLog.requestBody(
          request,
          bodyBytes,
          request.headers['content-type'],
        );
        RequestLogger.logLine(
          '[REQ $reqId] body=${RequestLogger.escape(description)}',
        );
      } else if (bodyBytes.length > _loggedBodyLimit) {
        // A file upload is bytes the log has no use for, and decoding them
        // would hold the body in memory a second and third time.
        RequestLogger.logLine(
          '[REQ $reqId] body=<${bodyBytes.length} bytes, not logged>',
        );
      } else if (bodyBytes.isNotEmpty) {
        final decoded = RequestLogger.safeDecodeUtf8(bodyBytes);
        // Elide first: a multi-MB image request drops to a few KB, which
        // brings it back under redactBody's JSON-parsing size limit.
        final bodyText = decoded.isNotEmpty
            ? LogRedactor.redactBody(RequestLogger.elidePayloads(decoded))
            : 'base64:${base64Encode(bodyBytes)}';
        RequestLogger.logLine(
          '[REQ $reqId] body=${RequestLogger.escape(bodyText)}',
        );
      }
    }

    try {
      if (_cancelToken.isCancelled) throw _cancelToken.cancelError!;
      final length = upload == null ? bodyBytes.length : request.contentLength!;
      if (length > 0) {
        reqHeaders[Headers.contentLengthHeader] = length.toString();
      }
      final options = Options(
        method: method,
        headers: reqHeaders,
        responseType: ResponseType.stream,
        followRedirects: request.followRedirects,
        maxRedirects: request.maxRedirects,
        receiveDataWhenStatusError: true,
      ).compose(_options, uri.toString(), cancelToken: _cancelToken);
      _cancelToken.requestOptions = options;
      // Dio's high-level response handler eagerly drains the socket into an
      // unbounded controller. Its public adapter preserves the transport and
      // proxy/timeout implementation while letting our consumer own demand.
      onRequestDispatched?.call(request);
      final resp = await _awaitResponseOrCancel(
        _adapter.fetch(
          options,
          upload ??
              (bodyBytes.isEmpty ? null : Stream<Uint8List>.value(bodyBytes)),
          _cancelToken.whenCancel,
        ),
        _cancelToken,
      );
      final statusCode = resp.statusCode;
      final headers = <String, String>{};
      resp.headers.forEach((name, values) {
        if (values.isEmpty) return;
        headers[name] = values.join(',');
      });

      if (logged && RequestLogger.enabled) {
        RequestLogger.logLine('[RES $reqId] status=$statusCode');
        if (headers.isNotEmpty) {
          RequestLogger.logLine('[RES $reqId] headers=${headerText(headers)}');
        }
      }

      final body = resp;
      final int? contentLength = (body.contentLength >= 0)
          ? body.contentLength
          : null;
      const maxErrorBodyBytes = 256 * 1024;

      final logChunks =
          logged && !media && RequestLogger.enabled && RequestLogger.saveOutput;
      MediaResponseLog? mediaBody =
          media &&
              logged &&
              RequestLogger.enabled &&
              (RequestLogger.saveOutput || statusCode >= 400)
          ? MediaResponseLog(
              headers.entries
                  .where((e) => e.key.toLowerCase() == 'content-type')
                  .firstOrNull
                  ?.value,
              contentLength,
            )
          : null;
      // Keep partial UTF-8 characters between transport chunks without
      // buffering or transforming the bytes delivered to the caller.
      ByteConversionSink? logDecoder = logChunks
          ? const Utf8Decoder(
              allowMalformed: true,
            ).startChunkedConversion(_ResponseLogSink(reqId))
          : null;
      void finishLog({required bool complete}) {
        final captured = mediaBody;
        mediaBody = null;
        if (captured != null &&
            RequestLogger.enabled &&
            (RequestLogger.saveOutput || statusCode >= 400)) {
          final summary = captured.finish(complete: complete);
          if (summary != null) {
            RequestLogger.logLine(
              '[RES $reqId] body=${RequestLogger.escape(summary)}',
            );
          }
        }
        final decoder = logDecoder;
        logDecoder = null;
        decoder?.close();
      }

      final controller = StreamController<List<int>>(sync: true);
      final responseState = _ResponseStreamState(body.stream, controller);
      controller.onListen = () {
        if (responseState.finished) return;
        Stream<Uint8List> source = body.stream;
        final timeout = options.receiveTimeout;
        if (timeout != null && timeout > Duration.zero) {
          // Stream.timeout suspends its timer while the consumer is paused.
          source = source.timeout(
            timeout,
            onTimeout: (sink) {
              sink.addError(
                DioException.receiveTimeout(
                  timeout: timeout,
                  requestOptions: options,
                ),
              );
              sink.close();
            },
          );
        }
        responseState.subscription = source.listen(
          (chunk) {
            // A synchronous consumer can cancel and close the decoder from
            // controller.add, so log this chunk before forwarding it.
            if (mediaBody != null) {
              if (RequestLogger.enabled &&
                  (RequestLogger.saveOutput || statusCode >= 400)) {
                mediaBody!.add(chunk);
              } else {
                mediaBody = null;
              }
            }
            logDecoder?.add(chunk);
            controller.add(chunk);
          },
          onError: (Object error, StackTrace stack) {
            responseState.finished = true;
            finishLog(complete: false);
            if (logged && RequestLogger.enabled) {
              RequestLogger.logLine(
                '[RES $reqId] error=${RequestLogger.escape(errorText(error))}',
              );
            }
            final failure =
                (statusCode < 200 || statusCode >= 300) &&
                    !_cancelToken.isCancelled &&
                    !(error is DioException &&
                        error.type == DioExceptionType.cancel)
                ? ProviderHttpException.bodyReadFailure(
                    statusCode,
                    headers,
                    error,
                  )
                : error;
            controller.addError(failure, stack);
            unawaited(controller.close());
          },
          onDone: () {
            responseState.finished = true;
            finishLog(complete: true);
            if (logged && RequestLogger.enabled) {
              RequestLogger.logLine('[RES $reqId] done');
            }
            unawaited(controller.close());
          },
          cancelOnError: true,
        );
      };
      controller.onPause = () => responseState.subscription?.pause();
      controller.onResume = () => responseState.subscription?.resume();
      controller.onCancel = () async {
        if (media && logged && !responseState.finished) {
          RequestLogger.logLine('[RES $reqId] done');
        }
        responseState.finished = true;
        finishLog(complete: false);
        final subscription = responseState.subscription;
        responseState.subscription = null;
        await subscription?.cancel();
      };
      _cancelResponseWithToken(_cancelToken, responseState);

      // Error payloads are small; read them now so the log does not depend
      // on the caller consuming the stream (and the viewer can parse body=).
      if (logged && !media && RequestLogger.enabled && statusCode >= 400) {
        final bytes = await _readLimited(controller.stream, maxErrorBodyBytes);
        final text = RequestLogger.safeDecodeUtf8(bytes);
        if (text.isNotEmpty) {
          RequestLogger.logLine(
            '[RES $reqId] body=${RequestLogger.escape(LogRedactor.redactBody(RequestLogger.elidePayloads(text)))}',
          );
        }
        RequestLogger.logLine('[RES $reqId] done');
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([if (bytes.isNotEmpty) bytes]),
          statusCode,
          contentLength: contentLength ?? (bytes.isEmpty ? 0 : bytes.length),
          request: request,
          headers: headers,
          isRedirect: resp.isRedirect,
          reasonPhrase: resp.statusMessage,
        );
      }

      return http.StreamedResponse(
        http.ByteStream(controller.stream),
        statusCode,
        contentLength: contentLength,
        request: request,
        headers: headers,
        isRedirect: resp.isRedirect,
        reasonPhrase: resp.statusMessage,
      );
    } on ProviderHttpException {
      // Logging may read an error body before send returns. Keep its response
      // metadata instead of wrapping it as an unclassified transport failure.
      rethrow;
    } on DioException catch (e) {
      if (logged && RequestLogger.enabled) {
        RequestLogger.logLine(
          '[RES $reqId] dio_error=${RequestLogger.escape(media ? errorText(e) : LogRedactor.redactText(RequestLogger.elidePayloads(e.toString())))}',
        );
        final status = e.response?.statusCode;
        if (status != null) {
          RequestLogger.logLine('[RES $reqId] status=$status');
        }
        final data = e.response?.data;
        if (data != null && data is! ResponseBody && !media) {
          RequestLogger.logLine(
            '[RES $reqId] body=${RequestLogger.escape(LogRedactor.redactBody(RequestLogger.elidePayloads(data.toString())))}',
          );
        }
      }
      throw TransportClientException(e, uri);
    } catch (e) {
      if (logged && RequestLogger.enabled) {
        RequestLogger.logLine(
          '[RES $reqId] error=${RequestLogger.escape(errorText(e))}',
        );
      }
      throw TransportClientException(e, uri);
    }
  }
}

class _ResponseLogSink implements Sink<String> {
  _ResponseLogSink(this.requestId);

  final int requestId;

  @override
  void add(String text) {
    if (text.isEmpty) return;
    RequestLogger.logLine(
      '[RES $requestId] chunk=${RequestLogger.escape(LogRedactor.redactBody(RequestLogger.elidePayloads(text)))}',
    );
  }

  @override
  void close() {}
}

Future<ResponseBody> _awaitResponseOrCancel(
  Future<ResponseBody> response,
  CancelToken token,
) {
  final result = Completer<ResponseBody>();
  // Clear the pending completer after either outcome so a shared conversation
  // token cannot retain responses from completed tool rounds.
  Completer<ResponseBody>? pending = result;
  unawaited(
    token.whenCancel.then((error) {
      final completion = pending;
      pending = null;
      completion?.completeError(error, error.stackTrace);
    }),
  );
  response
      .then<void>(
        (body) async {
          final completion = pending;
          pending = null;
          if (completion == null) {
            // IO adapters may still be waiting for DNS/TLS when cancellation
            // wins. Release any body that arrives after the caller has left.
            await body.stream.listen((_) {}, onError: (Object _) {}).cancel();
          } else {
            completion.complete(body);
          }
        },
        onError: (Object error, StackTrace stack) {
          final completion = pending;
          pending = null;
          completion?.completeError(error, stack);
        },
      )
      // A late transport/cleanup error must not report cancellation twice.
      .ignore();
  return result.future;
}

// The shared conversation token can outlive many tool rounds. Retain each
// response only weakly so completed streams and their buffers can be collected.
void _cancelResponseWithToken(CancelToken token, _ResponseStreamState state) {
  final weakState = WeakReference(state);
  token.whenCancel.then((error) => weakState.target?.cancel(error));
}

class _ResponseStreamState {
  _ResponseStreamState(this.source, this.controller);

  final Stream<Uint8List> source;
  final StreamController<List<int>> controller;
  StreamSubscription<Uint8List>? subscription;
  bool finished = false;

  Future<void> cancel(Object error) async {
    if (finished || controller.isClosed) return;
    finished = true;
    // A caller can cancel between receiving headers and listening to the body.
    // Cancel that unopened body too, rather than leaving its socket alive.
    final active =
        subscription ?? source.listen((_) {}, onError: (Object _) {});
    // addError can synchronously invoke onCancel. Detach the subscription
    // first so that reentrant cancellation cannot make us listen again.
    subscription = null;
    controller.addError(error);
    unawaited(controller.close());
    await active.cancel();
  }
}
