import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

List<int> _random() {
  final rng = Random.secure();
  return List.generate(32, (_) => rng.nextInt(256));
}

bool isLanAddress(InternetAddress ip) {
  final b = ip.rawAddress;
  return b.length == 4 &&
      (b[0] == 10 ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168));
}

class LanInvite {
  final InternetAddress address;
  final int port;
  final List<int> _key;
  LanInvite._(this.address, this.port, this._key);
  String get code => 'KLAN1:${address.address}:$port:${base64Url.encode(_key)}';
  factory LanInvite.parse(String value) {
    final parts = value.trim().split(':');
    if (parts.length != 4 ||
        parts.first != 'KLAN1' ||
        parts.last.length != 44) {
      throw const FormatException();
    }
    final ip = InternetAddress.tryParse(parts[1]);
    final port = int.tryParse(parts[2]);
    final key = base64Url.decode(parts.last);
    if (ip == null ||
        !isLanAddress(ip) ||
        port == null ||
        port < 1024 ||
        port > 65535 ||
        key.length != 32) {
      throw const FormatException();
    }
    final invite = LanInvite._(ip, port, key);
    if (invite.code != value.trim()) throw const FormatException();
    return invite;
  }
}

/// One connection per invite. Both callbacks must use the password-protected
/// Kelivo backup format; no plaintext archive is sent over the socket.
class LanSync {
  ServerSocket? _listener;
  Socket? _socket;
  bool _closed = false;
  bool _started = false;
  Timer? _deadline;
  void close() {
    _closed = true;
    _deadline?.cancel();
    unawaited(_listener?.close());
    _socket?.destroy();
  }

  void _check() {
    if (_closed) throw const SocketException('Session closed');
  }

  Future<void> run({
    InternetAddress? host,
    LanInvite? join,
    required void Function(String) onInvite,
    required Future<File> Function(String password) exportEncrypted,
    required Future<void> Function(File file, String password) mergeEncrypted,
    required Future<void> Function(File file) releaseExport,
    required void Function() onTransfer,
    void Function(int percent)? onProgress,
    required void Function() onMerge,
  }) async {
    if (_started || (host == null) == (join == null)) {
      throw StateError('Invalid session');
    }
    _started = true;
    _check();
    final serving = host != null;
    final key = join?._key ?? _random();
    File? outgoing;
    Directory? temp;
    try {
      _deadline = Timer(const Duration(minutes: 2), close);
      if (host != null) {
        if (!isLanAddress(host)) throw const FormatException();
        final listener = _listener = await ServerSocket.bind(
          host,
          0,
          backlog: 1,
        );
        _check();
        onInvite(LanInvite._(host, listener.port, key).code);
        _socket = await listener.first;
        await listener.close();
        _listener = null;
        if (!isLanAddress(_socket!.remoteAddress)) {
          throw const FormatException();
        }
      } else {
        _socket = await Socket.connect(
          join!.address,
          join.port,
          timeout: const Duration(seconds: 10),
        );
      }
      _check();
      final socket = _socket!;
      unawaited(socket.done.then<void>((_) {}, onError: (Object _) {}));
      final input = _Reader(socket);
      final nonce = _random();
      socket.add(nonce);
      final peer = await input.read(32).timeout(const Duration(seconds: 10));
      final transcript = serving ? [...nonce, ...peer] : [...peer, ...nonce];
      List<int> tag(String label) => Hmac(
        sha256,
        key,
      ).convert([...utf8.encode('KLAN1:$label:'), ...transcript]).bytes;
      Future<void> confirm(String phase) async {
        socket.add(tag('$phase:$serving'));
        await socket.flush();
        final expected = tag('$phase:${!serving}');
        final got = await input.read(32);
        var diff = 0;
        for (var i = 0; i < 32; i++) {
          diff |= got[i] ^ expected[i];
        }
        if (diff != 0) throw const FormatException('Authentication failed');
      }

      await confirm('pair').timeout(const Duration(seconds: 10));
      _check();
      _deadline?.cancel();
      _deadline = Timer(const Duration(minutes: 30), close);
      outgoing = await exportEncrypted(
        base64Url.encode(tag('archive:$serving')),
      );
      _check();
      temp = await Directory.systemTemp.createTemp('kelivo_lan_');
      final incoming = File('${temp.path}/incoming.kbackup');
      onTransfer();
      const maxSize = 8 * 1024 * 1024 * 1024;
      final size = await outgoing.length();
      if (size <= 0 || size > maxSize) {
        throw const FormatException('Archive size');
      }
      socket.add((ByteData(8)..setUint64(0, size)).buffer.asUint8List());
      final length = ByteData.sublistView(await input.read(8)).getUint64(0);
      if (length <= 0 || length > maxSize) {
        throw const FormatException('Archive size');
      }
      var transferred = 0;
      var lastPercent = -1;
      void advance(int bytes) {
        transferred += bytes;
        final percent = transferred * 100 ~/ (size + length);
        if (percent != lastPercent) {
          lastPercent = percent;
          onProgress?.call(percent);
        }
      }

      advance(0);
      Future<void> send() async {
        await socket.addStream(
          outgoing!.openRead().map((chunk) {
            advance(chunk.length);
            return chunk;
          }),
        );
        await socket.flush();
      }

      Future<void> receive() async {
        final writer = await incoming.open(mode: FileMode.write);
        try {
          for (var left = length; left > 0;) {
            final bytes = await input.read(min(left, 256 * 1024));
            await writer.writeFrom(bytes);
            advance(bytes.length);
            left -= bytes.length;
          }
        } finally {
          await writer.close();
        }
      }

      Future<void> guarded(Future<void> operation) async {
        try {
          await operation;
        } catch (_) {
          close();
          rethrow;
        }
      }

      await Future.wait([guarded(send()), guarded(receive())]);
      await confirm('received');
      _check();
      onMerge();
      await mergeEncrypted(
        incoming,
        base64Url.encode(tag('archive:${!serving}')),
      );
      await confirm('merged');
      await socket.close();
    } finally {
      close();
      try {
        if (temp != null) await temp.delete(recursive: true);
      } finally {
        if (outgoing != null) await releaseExport(outgoing);
      }
    }
  }
}

class _Reader {
  final StreamIterator<Uint8List> chunks;
  Uint8List pending = Uint8List(0);
  _Reader(Socket socket) : chunks = StreamIterator(socket);
  Future<Uint8List> read(int count) async {
    final result = Uint8List(count);
    var pos = 0;
    while (pos < count) {
      if (pending.isEmpty) {
        if (!await chunks.moveNext()) {
          throw const SocketException('Disconnected');
        }
        pending = chunks.current;
      }
      final n = min(count - pos, pending.length);
      result.setRange(pos, pos + n, pending);
      pending = Uint8List.sublistView(pending, n);
      pos += n;
    }
    return result;
  }
}
