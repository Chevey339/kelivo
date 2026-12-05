import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Restore verifies large files several times across independent trust boundaries.
final Hash backupSha256 = Platform.isIOS || Platform.isMacOS
    ? const _CommonCryptoSha256()
    : sha256;

final class _CommonCryptoSha256 extends Hash {
  const _CommonCryptoSha256();

  @override
  int get blockSize => 64;

  @override
  ByteConversionSink startChunkedConversion(Sink<Digest> sink) =>
      _CommonCryptoSink(sink);
}

// Public CC_SHA256_CTX from CommonCrypto/CommonDigest.h consists of two
// count words, eight hash words and sixteen buffer words. Typed data keeps
// these buffers owned by the VM even when a restore isolate is cancelled.
@Native<Int32 Function(Pointer<Uint32>)>(symbol: 'CC_SHA256_Init', isLeaf: true)
external int _init(Pointer<Uint32> context);

@Native<Int32 Function(Pointer<Uint32>, Pointer<Uint8>, Uint32)>(
  symbol: 'CC_SHA256_Update',
  isLeaf: true,
)
external int _update(Pointer<Uint32> context, Pointer<Uint8> bytes, int size);

@Native<Int32 Function(Pointer<Uint8>, Pointer<Uint32>)>(
  symbol: 'CC_SHA256_Final',
  isLeaf: true,
)
external int _finish(Pointer<Uint8> digest, Pointer<Uint32> context);

final class _CommonCryptoSink extends ByteConversionSink {
  _CommonCryptoSink(this.output) {
    if (_init(_context.address) != 1) throw StateError('sha256_init');
  }

  final Sink<Digest> output;
  final Uint32List _context = Uint32List(2 + 8 + 16);
  bool _closed = false;

  @override
  void add(List<int> chunk) {
    if (_closed) throw StateError('sha256_closed');
    if (chunk.isEmpty) return;
    final bytes = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
    // CC_LONG is 32-bit. Keep leaf calls short even for a large input.
    const blockSize = 1024 * 1024;
    for (var offset = 0; offset < bytes.length; offset += blockSize) {
      final block = bytes.length <= blockSize
          ? bytes
          : Uint8List.sublistView(
              bytes,
              offset,
              (offset + blockSize).clamp(0, bytes.length),
            );
      if (_update(_context.address, block.address, block.length) != 1) {
        throw StateError('sha256_update');
      }
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    final result = Uint8List(32);
    if (_finish(result.address, _context.address) != 1) {
      throw StateError('sha256_final');
    }
    output
      ..add(Digest(result))
      ..close();
  }
}
