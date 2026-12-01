import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Opens an HTTP connection to a validated address, optionally via CONNECT.
Future<ConnectionTask<Socket>> startPinnedHttpSocket(
  InternetAddress address,
  int port, {
  String? tlsHostname,
  Uri? proxy,
}) async {
  if (proxy == null && tlsHostname == null) {
    return Socket.startConnect(address, port);
  }
  final tcp = await RawSocket.startConnect(
    proxy?.host ?? address,
    proxy?.port ?? port,
  );
  RawSocket? pending;
  final cancelled = Completer<Socket>();

  void checkActive() {
    if (cancelled.isCompleted) {
      throw const SocketException('Image connection cancelled');
    }
  }

  final connection = tcp.socket.then((socket) async {
    pending = socket;
    RawSocket transport = socket;
    try {
      checkActive();
      StreamSubscription<RawSocketEvent>? subscription;
      if (proxy != null) {
        if (proxy.isScheme('https')) {
          transport = await RawSecureSocket.secure(socket, host: proxy.host);
          checkActive();
        }
        subscription = await _openHttpTunnel(transport, proxy, address, port);
        checkActive();
      }
      if (tlsHostname != null) {
        transport = await RawSecureSocket.secure(
          transport,
          subscription: subscription,
          host: tlsHostname,
        );
        subscription = null;
        checkActive();
      }
      return _HttpSocket(socket, transport, subscription);
    } catch (_) {
      if (!identical(transport, socket)) unawaited(transport.close());
      unawaited(socket.close());
      rethrow;
    }
  });
  return ConnectionTask.fromSocket(
    Future.any([connection, cancelled.future]),
    () {
      if (cancelled.isCompleted) return;
      cancelled.completeError(
        const SocketException('Image connection cancelled'),
      );
      tcp.cancel();
      // Keep the TCP peer cancelable during CONNECT and either TLS handshake.
      final socket = pending;
      if (socket != null) unawaited(socket.close());
    },
  );
}

Future<StreamSubscription<RawSocketEvent>> _openHttpTunnel(
  RawSocket socket,
  Uri proxy,
  InternetAddress address,
  int port,
) async {
  // Send the checked numeric address so the proxy cannot re-resolve the URL.
  final host = address.type == InternetAddressType.IPv6
      ? '[${address.address}]'
      : address.address;
  final authority = '$host:$port';
  final request = StringBuffer(
    'CONNECT $authority HTTP/1.1\r\nHost: $authority\r\n',
  );
  if (proxy.userInfo.isNotEmpty) {
    final separator = proxy.userInfo.indexOf(':');
    final username = separator < 0
        ? proxy.userInfo
        : proxy.userInfo.substring(0, separator);
    final password = separator < 0
        ? ''
        : proxy.userInfo.substring(separator + 1);
    final credentials = utf8.encode(
      '${Uri.decodeComponent(username)}:${Uri.decodeComponent(password)}',
    );
    request.write(
      'Proxy-Authorization: Basic ${base64Encode(credentials)}\r\n',
    );
  }
  request.write('\r\n');
  final bytes = utf8.encode(request.toString());
  final response = Completer<void>();
  final header = BytesBuilder();
  const maxHeaderBytes = 16 * 1024;
  var sent = 0;
  var received = 0;
  var suffix = 0;

  void fail(Object error, [StackTrace? stack]) {
    if (!response.isCompleted) response.completeError(error, stack);
  }

  final events = socket.listen(
    (event) {
      if (response.isCompleted) return;
      try {
        if (event == RawSocketEvent.write) {
          sent += socket.write(bytes, sent);
          socket.writeEventsEnabled = sent < bytes.length;
          return;
        }
        if (event != RawSocketEvent.read) {
          throw const SocketException('Proxy closed the connection');
        }
        // Stop reading exactly at the end of the response headers. Any bytes
        // after that belong to the tunnel and stay in the socket.
        while (socket.available() > 0) {
          final next = socket.read(1);
          if (next == null || next.isEmpty) return;
          if (++received > maxHeaderBytes) {
            throw const HttpException('Proxy response headers are too large');
          }
          final byte = next.single;
          header.addByte(byte);
          suffix = ((suffix << 8) | byte) & 0xffffffff;
          if (suffix != 0x0d0a0d0a) continue;
          final statusLine = latin1
              .decode(header.takeBytes())
              .split('\r\n')
              .first;
          final match = RegExp(
            r'^HTTP/1\.[01] ([0-9]{3})(?: |$)',
          ).firstMatch(statusLine);
          final status = int.tryParse(match?.group(1) ?? '');
          if (status != null &&
              status >= 100 &&
              status < 200 &&
              status != 101) {
            suffix = 0;
            continue;
          }
          if (status == null || status < 200 || status >= 300) {
            throw HttpException(
              'Proxy rejected CONNECT (${status ?? 'invalid response'})',
            );
          }
          socket
            ..readEventsEnabled = false
            ..writeEventsEnabled = false;
          response.complete();
          return;
        }
      } catch (error, stack) {
        fail(error, stack);
      }
    },
    onError: fail,
    onDone: () => fail(const SocketException('Proxy closed the connection')),
  );
  socket
    ..readEventsEnabled = true
    ..writeEventsEnabled = true;
  await response.future;
  return events;
}

/// Adapts a raw stream for dart:io's HTTP parser and writer.
final class _HttpSocket extends StreamView<Uint8List> implements Socket {
  _HttpSocket(
    RawSocket tcp,
    RawSocket raw,
    StreamSubscription<RawSocketEvent>? subscription,
  ) : this._(tcp, raw, StreamController(), subscription);

  _HttpSocket._(
    this._tcp,
    this._raw,
    this._input,
    StreamSubscription<RawSocketEvent>? subscription,
  ) : super(_input.stream) {
    _raw
      ..readEventsEnabled = false
      ..writeEventsEnabled = false;
    _input
      ..onListen = _enableRead
      ..onResume = _enableRead
      ..onPause = _disableRead
      ..onCancel = _disableRead;
    void onError(Object error, StackTrace stack) {
      if (!_input.isClosed) _input.addError(error, stack);
      destroy();
    }

    if (subscription == null) {
      _raw.listen(_onEvent, onError: onError, onDone: destroy);
    } else {
      subscription
        ..onData(_onEvent)
        ..onError(onError)
        ..onDone(destroy);
    }
  }

  final RawSocket _tcp;
  final RawSocket _raw;
  final StreamController<Uint8List> _input;
  late final IOSink _output = IOSink(_HttpSocketWriter(this));
  Completer<void>? _writable;
  bool _closed = false;

  void _enableRead() {
    if (!_closed) _raw.readEventsEnabled = true;
  }

  void _disableRead() {
    if (!_closed) _raw.readEventsEnabled = false;
  }

  void _onEvent(RawSocketEvent event) {
    if (_closed) return;
    if (event == RawSocketEvent.read) {
      if (_input.isClosed) return;
      final data = _raw.read();
      if (data != null) _input.add(data);
    } else if (event == RawSocketEvent.write) {
      _wakeWriter();
    } else if (event == RawSocketEvent.readClosed) {
      unawaited(_input.close());
    } else if (event == RawSocketEvent.closed) {
      destroy();
    }
  }

  void _wakeWriter() {
    final waiting = _writable;
    _writable = null;
    waiting?.complete();
  }

  Future<void> _send(List<int> bytes) async {
    var offset = 0;
    while (offset < bytes.length) {
      if (_closed) throw const SocketException('Image connection closed');
      offset += _raw.write(bytes, offset);
      if (offset < bytes.length) {
        final ready = _writable = Completer<void>();
        _raw.writeEventsEnabled = true;
        await ready.future;
      }
    }
  }

  @override
  void destroy() {
    if (_closed) return;
    _closed = true;
    _wakeWriter();
    if (!identical(_raw, _tcp)) unawaited(_raw.close());
    unawaited(_tcp.close());
    unawaited(_input.close());
  }

  @override
  InternetAddress get address => _raw.address;
  @override
  InternetAddress get remoteAddress => _raw.remoteAddress;
  @override
  int get port => _raw.port;
  @override
  int get remotePort => _raw.remotePort;
  @override
  bool setOption(SocketOption option, bool enabled) =>
      _raw.setOption(option, enabled);
  @override
  Uint8List getRawOption(RawSocketOption option) => _raw.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => _raw.setRawOption(option);
  @override
  Encoding get encoding => _output.encoding;
  @override
  set encoding(Encoding value) => _output.encoding = value;
  @override
  void add(List<int> data) => _output.add(data);
  @override
  Future<void> addStream(Stream<List<int>> stream) => _output.addStream(stream);
  @override
  Future<void> flush() => _output.flush();
  @override
  Future<void> close() => _output.close();
  @override
  Future<void> get done => _output.done;
  @override
  void write(Object? object) => _output.write(object);
  @override
  void writeln([Object? object = '']) => _output.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _output.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _output.writeCharCode(charCode);
  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      throw UnsupportedError('Cannot send errors on a socket');

  // The connection factory has already prepared the transport.
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _HttpSocketWriter implements StreamConsumer<List<int>> {
  _HttpSocketWriter(this.socket);

  final _HttpSocket socket;

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      await socket._send(chunk);
    }
  }

  @override
  Future<void> close() async {
    if (!socket._closed) socket._raw.shutdown(SocketDirection.send);
  }
}
