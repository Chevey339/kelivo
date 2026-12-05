import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:sodium/sodium.ffi.dart' show LibSodiumFFI, SodiumPointer;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pointycastle/export.dart';

import '../../models/backup_encryption_algorithm.dart';
import 'backup_cancel_token.dart';
import 'backup_isolate_runner.dart';
import 'backup_task_progress.dart';
import 'backup_sodium.dart';

typedef BackupPasswordPrompt = Future<String?> Function({required bool retry});

final class BackupDecryptionException implements Exception {
  const BackupDecryptionException();

  @override
  String toString() => 'backup_decryption_failed';
}

/// KELIVENC (8 bytes), version (1), salt (16), nonce prefix (8),
/// plaintext length (8, big endian), followed by 1 MiB authenticated chunks.
/// Each chunk has a 16-byte tag; even an empty file has one authenticated chunk.
/// Version 3 uses AES-256-GCM and version 4 uses ChaCha20-Poly1305. Both
/// derive a 32-byte key with Argon2id v1.3, 19 MiB, 2 passes and 1 lane.
/// Version 2 uses AES-256-GCM with PBKDF2-HMAC-SHA256 (600000 iterations).
/// KDF costs are fixed by the format version, never taken from untrusted input.
/// Nonces are prefix || uint32_be(index); AAD is header || uint32_be(index).
/// Binding the total length and index prevents truncation and reordering.
/// Version 1 was an unreleased whole-file stream and is deliberately rejected.
abstract final class BackupEncryption {
  static const extension = 'kbackup';
  static final _magic = ascii.encode('KELIVENC');
  static const _headerLength = 41;
  static const _chunkSize = 1024 * 1024;
  static const _tagSize = 16;
  static const _maxPlaintextBytes = 16 * 1024 * 1024 * 1024;

  @visibleForTesting
  static bool debugDisableSodium = false;

  /// Device-only password verifier. Its independent random salt never occurs
  /// in an archive, so this value cannot be used as an archive key.
  static Future<String> passwordVerifier(String password, {String? existing}) {
    final useSodium = !debugDisableSodium;
    return Isolate.run(() {
      final random = Random.secure();
      final salt = existing == null
          ? Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)))
          : base64Decode(existing).sublist(0, 16);
      final bytes = Uint8List.fromList(utf8.encode(password));
      try {
        final derived = _deriveKey(
          bytes,
          salt,
          3,
          useSodium ? backupSodium : null,
        );
        try {
          return base64Encode([...salt, ...derived]);
        } finally {
          derived.fillRange(0, derived.length, 0);
        }
      } finally {
        bytes.fillRange(0, bytes.length, 0);
      }
    });
  }

  static Future<bool> isEncrypted(File file) async {
    final input = await file.open();
    try {
      final prefix = await input.read(_magic.length);
      return _hasMagic(prefix);
    } finally {
      await input.close();
    }
  }

  static bool _hasMagic(List<int> bytes) {
    if (bytes.length < _magic.length) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  /// The destination must be in a private temporary directory. Callers own
  /// cleanup after cancellation, using the worker's exit signal before deletion.
  /// Decrypted output must never be consumed until this future succeeds.
  static Future<void> encryptFile({
    required File source,
    required File destination,
    required String password,
    BackupEncryptionAlgorithm algorithm = BackupEncryptionAlgorithm.aes256Gcm,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) => _transform(
    source,
    destination,
    password,
    algorithm,
    onProgress,
    cancelToken,
  );

  static Future<void> decryptFile({
    required File source,
    required File destination,
    required String password,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) =>
      _transform(source, destination, password, null, onProgress, cancelToken);

  static Future<void> _transform(
    File source,
    File destination,
    String password,
    BackupEncryptionAlgorithm? writeAlgorithm,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  ) {
    if (password.isEmpty) throw ArgumentError('backup_password_empty');
    if (source.absolute.path == destination.absolute.path) {
      throw ArgumentError('backup_encryption_same_file');
    }
    return runBackupIsolate<void, _EncryptionArgs>(
      body: _transformInIsolate,
      payload: (
        source: source.path,
        destination: destination.path,
        password: password,
        writeAlgorithm: writeAlgorithm,
        useSodium: !debugDisableSodium,
      ),
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  static void _transformInIsolate(
    BackupIsolateContext ctx,
    _EncryptionArgs args,
  ) {
    ctx.throwIfCancelled();
    final writeAlgorithm = args.writeAlgorithm;
    final encrypt = writeAlgorithm != null;
    final phase = encrypt ? BackupPhase.encrypting : BackupPhase.decrypting;
    ctx.reportProgress(BackupProgress(phase: phase, processed: 0));
    final input = File(args.source).openSync();
    RandomAccessFile? output;
    Uint8List? key;
    final password = Uint8List.fromList(utf8.encode(args.password));
    var complete = false;
    try {
      final inputLength = input.lengthSync();
      final header = Uint8List(_headerLength);
      late final BackupEncryptionAlgorithm algorithm;
      late final int plaintextLength;
      if (writeAlgorithm != null) {
        algorithm = writeAlgorithm;
        plaintextLength = inputLength;
        if (plaintextLength > _maxPlaintextBytes) {
          throw const FormatException('backup_encryption_size');
        }
        final random = Random.secure();
        header
          ..setRange(0, _magic.length, _magic)
          ..[8] = algorithm.archiveVersion
          ..setRange(9, 33, List.generate(24, (_) => random.nextInt(256)));
        ByteData.sublistView(header).setUint64(33, plaintextLength, Endian.big);
      } else {
        readChunkInto(input, header, _headerLength);
        if (!_hasMagic(header)) {
          throw const FormatException('backup_encryption_header');
        }
        algorithm = BackupEncryptionAlgorithm.fromArchiveVersion(header[8]);
        plaintextLength = ByteData.sublistView(
          header,
        ).getUint64(33, Endian.big);
        if (plaintextLength < 0 || plaintextLength > _maxPlaintextBytes) {
          throw const FormatException('backup_encryption_size');
        }
      }
      final chunks = max(1, (plaintextLength + _chunkSize - 1) ~/ _chunkSize);
      if (!encrypt &&
          inputLength != _headerLength + plaintextLength + chunks * _tagSize) {
        throw const FormatException('backup_encryption_size');
      }
      final sodium = args.useSodium ? backupSodium : null;
      key = _deriveKey(password, header.sublist(9, 25), header[8], sodium);
      ctx.throwIfCancelled();
      output = File(args.destination).openSync(mode: FileMode.write);
      if (encrypt) output.writeFromSync(header);
      _transformChunks(
        ctx,
        input,
        output,
        header,
        key,
        algorithm,
        sodium,
        encrypt: encrypt,
        plaintextLength: plaintextLength,
        chunks: chunks,
      );
      if (input.readByteSync() != -1) {
        throw const FormatException('backup_encryption_size');
      }
      ctx.throwIfCancelled();
      complete = true;
    } on InvalidCipherTextException {
      throw const BackupDecryptionException();
    } finally {
      password.fillRange(0, password.length, 0);
      key?.fillRange(0, key.length, 0);
      input.closeSync();
      output?.closeSync();
      if (!complete && output != null) File(args.destination).deleteSync();
    }
  }

  // Each buffer also has a native finalizer if a backup worker is killed.
  // The arena releases and wipes them at ordinary scope exit.
  static SodiumPointer<UnsignedChar> _buffer(
    Arena arena,
    LibSodiumFFI sodium,
    int size,
  ) {
    final capacity = max(1, size);
    final ptr = sodium.sodium_malloc(capacity);
    if (ptr == nullptr) throw const OutOfMemoryError();
    final buffer = SodiumPointer<UnsignedChar>.raw(
      sodium,
      ptr.cast(),
      capacity,
    );
    arena.onReleaseAll(buffer.dispose);
    return buffer;
  }

  static void _transformChunks(
    BackupIsolateContext ctx,
    RandomAccessFile input,
    RandomAccessFile output,
    Uint8List header,
    Uint8List key,
    BackupEncryptionAlgorithm algorithm,
    LibSodiumFFI? sodium, {
    required bool encrypt,
    required int plaintextLength,
    required int chunks,
  }) {
    final capacity = min(_chunkSize, plaintextLength);
    final inputCapacity = capacity + (encrypt ? 0 : _tagSize);
    final outputCapacity = capacity + (encrypt ? _tagSize : 0);
    void transfer(
      Uint8List source,
      Uint8List destination,
      Uint8List nonce,
      Uint8List aad,
      int Function(int size) process,
    ) {
      nonce.setRange(0, 8, header, 25);
      aad.setRange(0, _headerLength, header);
      final nonceData = ByteData.sublistView(nonce);
      final aadData = ByteData.sublistView(aad);
      var processed = 0;
      for (var index = 0; index < chunks; index++) {
        ctx.throwIfCancelled();
        nonceData.setUint32(8, index, Endian.big);
        aadData.setUint32(_headerLength, index, Endian.big);
        final count = min(_chunkSize, plaintextLength - processed);
        final inputSize = count + (encrypt ? 0 : _tagSize);
        readChunkInto(input, source, inputSize);
        // Authenticate the entire chunk before publishing any plaintext.
        final written = process(inputSize);
        output.writeFromSync(destination, 0, written);
        processed += count;
        ctx.reportProgress(
          BackupProgress(
            phase: encrypt ? BackupPhase.encrypting : BackupPhase.decrypting,
            processed: processed,
            total: plaintextLength,
            unit: BackupProgressUnit.bytes,
          ),
        );
      }
    }

    final aes = algorithm == BackupEncryptionAlgorithm.aes256Gcm;
    if (sodium == null ||
        (aes && sodium.crypto_aead_aes256gcm_is_available() == 0)) {
      final source = Uint8List(inputCapacity);
      final destination = Uint8List(outputCapacity);
      final nonce = Uint8List(12);
      final aad = Uint8List(_headerLength + 4);
      final keyParameter = KeyParameter(key);
      transfer(source, destination, nonce, aad, (size) {
        final parameters = AEADParameters(
          keyParameter,
          _tagSize * 8,
          nonce,
          aad,
        );
        if (aes) {
          final cipher = GCMBlockCipher(AESEngine())..init(encrypt, parameters);
          final n = cipher.processBytes(source, 0, size, destination, 0);
          return n + cipher.doFinal(destination, n);
        }
        final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
          ..init(encrypt, parameters);
        final n = cipher.processBytes(source, 0, size, destination, 0);
        try {
          return n + cipher.doFinal(destination, n);
        } on ArgumentError {
          // PointyCastle reports ChaCha tag mismatches as ArgumentError.
          if (encrypt) rethrow;
          throw const BackupDecryptionException();
        }
      });
      return;
    }

    using((arena) {
      final source = _buffer(arena, sodium, inputCapacity);
      final destination = _buffer(arena, sodium, outputCapacity);
      final keyBuffer = _buffer(arena, sodium, key.length)..fill(key);
      final nonce = _buffer(arena, sodium, 12);
      final aad = _buffer(arena, sodium, _headerLength + 4);
      final seal = aes
          ? sodium.crypto_aead_aes256gcm_encrypt
          : sodium.crypto_aead_chacha20poly1305_ietf_encrypt;
      final open = aes
          ? sodium.crypto_aead_aes256gcm_decrypt
          : sodium.crypto_aead_chacha20poly1305_ietf_decrypt;
      transfer(
        source.asListView(),
        destination.asListView(),
        nonce.asListView(),
        aad.asListView(),
        (size) {
          if (encrypt) {
            final status = seal(
              destination.ptr,
              nullptr,
              source.ptr,
              size,
              aad.ptr,
              aad.count,
              nullptr,
              nonce.ptr,
              keyBuffer.ptr,
            );
            if (status != 0) throw StateError('backup_encryption_failed');
            return size + _tagSize;
          }
          final status = open(
            destination.ptr,
            nullptr,
            nullptr,
            source.ptr,
            size,
            aad.ptr,
            aad.count,
            nonce.ptr,
            keyBuffer.ptr,
          );
          if (status != 0) throw const BackupDecryptionException();
          return size - _tagSize;
        },
      );
    });
  }

  // Keep the Argon2 workspace local to derivation so it is not retained during
  // archive processing. The whole operation runs on the cancellable worker.
  static Uint8List _deriveKey(
    Uint8List password,
    Uint8List salt,
    int version,
    LibSodiumFFI? sodium,
  ) {
    if (version == 2) {
      final kdf = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
        ..init(Pbkdf2Parameters(salt, 600000, 32));
      return kdf.process(password);
    }
    const passes = 2;
    const memoryKiB = 19 * 1024;
    if (sodium == null) {
      final kdf = Argon2BytesGenerator()
        ..init(
          Argon2Parameters(
            Argon2Parameters.ARGON2_id,
            salt,
            desiredKeyLength: 32,
            memory: memoryKiB,
            iterations: passes,
            lanes: 1,
            version: Argon2Parameters.ARGON2_VERSION_13,
          ),
        );
      return kdf.process(password);
    }
    return using((arena) {
      final pw = _buffer(arena, sodium, password.length)..fill(password);
      final saltBuffer = _buffer(arena, sodium, salt.length)..fill(salt);
      final key = _buffer(arena, sodium, 32);
      final status = sodium.crypto_pwhash(
        key.ptr,
        32,
        pw.ptr.cast(),
        password.length,
        saltBuffer.ptr,
        passes,
        memoryKiB * 1024,
        sodium.crypto_pwhash_alg_argon2id13(),
      );
      if (status != 0) throw StateError('backup_key_derivation_failed');
      return Uint8List.fromList(key.asListView<Uint8List>());
    });
  }

  @visibleForTesting
  static void readChunkInto(
    RandomAccessFile input,
    Uint8List bytes,
    int length,
  ) {
    var offset = 0;
    while (offset < length) {
      final count = input.readIntoSync(bytes, offset, length);
      if (count == 0) throw const FormatException('backup_encryption_size');
      offset += count;
    }
  }
}

typedef _EncryptionArgs = ({
  String source,
  String destination,
  String password,
  BackupEncryptionAlgorithm? writeAlgorithm,
  bool useSodium,
});
