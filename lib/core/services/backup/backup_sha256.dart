import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'backup_sodium.dart';

final Hash backupSha256 = _apple || backupSodium != null
    ? const _NativeSha256()
    : sha256;
final _apple = Platform.isIOS || Platform.isMacOS;

final class _NativeSha256 extends Hash {
  const _NativeSha256();

  @override
  int get blockSize => 64;

  @override
  ByteConversionSink startChunkedConversion(Sink<Digest> sink) =>
      _Sha256Sink(sink);
}

// Public CC_SHA256_CTX from CommonCrypto/CommonDigest.h consists of two
// count words, eight hash words and sixteen buffer words. Typed data keeps
// these buffers owned by the VM even when a restore isolate is cancelled.
@Native<Int32 Function(Pointer<Uint64>)>(symbol: 'CC_SHA256_Init', isLeaf: true)
external int _init(Pointer<Uint64> context);

@Native<Int32 Function(Pointer<Uint64>, Pointer<Uint8>, Uint32)>(
  symbol: 'CC_SHA256_Update',
  isLeaf: true,
)
external int _update(Pointer<Uint64> context, Pointer<Uint8> bytes, int size);

@Native<Int32 Function(Pointer<Uint8>, Pointer<Uint64>)>(
  symbol: 'CC_SHA256_Final',
  isLeaf: true,
)
external int _finish(Pointer<Uint8> digest, Pointer<Uint64> context);

const _sodiumAsset = 'package:sodium/libsodium';

@Native<Int32 Function(Pointer<Uint64>)>(
  assetId: _sodiumAsset,
  symbol: 'crypto_hash_sha256_init',
  isLeaf: true,
)
external int _sodiumInit(Pointer<Uint64> context);

@Native<Int32 Function(Pointer<Uint64>, Pointer<Uint8>, Uint64)>(
  assetId: _sodiumAsset,
  symbol: 'crypto_hash_sha256_update',
  isLeaf: true,
)
external int _sodiumUpdate(
  Pointer<Uint64> context,
  Pointer<Uint8> bytes,
  int size,
);

@Native<Int32 Function(Pointer<Uint64>, Pointer<Uint8>)>(
  assetId: _sodiumAsset,
  symbol: 'crypto_hash_sha256_final',
  isLeaf: true,
)
external int _sodiumFinish(Pointer<Uint64> context, Pointer<Uint8> digest);

final class _Sha256Sink extends ByteConversionSink {
  _Sha256Sink(this.output) {
    if (_apple
        ? _init(_context.address) != 1
        : _sodiumInit(_context.address) != 0) {
      throw StateError('sha256_init');
    }
  }

  final Sink<Digest> output;
  // Both C structs fit these aligned, VM-owned words. Ask the bundled
  // library for its ABI size; Apple's public struct has 26 32-bit words.
  static final _words = _apple
      ? 13
      : (backupSodium!.crypto_hash_sha256_statebytes() + 7) ~/ 8;
  final Uint64List _context = Uint64List(_words);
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
      if (_apple
          ? _update(_context.address, block.address, block.length) != 1
          : _sodiumUpdate(_context.address, block.address, block.length) != 0) {
        throw StateError('sha256_update');
      }
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    final result = Uint8List(32);
    if (_apple
        ? _finish(result.address, _context.address) != 1
        : _sodiumFinish(_context.address, result.address) != 0) {
      throw StateError('sha256_final');
    }
    output
      ..add(Digest(result))
      ..close();
  }
}
