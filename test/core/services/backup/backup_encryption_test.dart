import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/models/backup_encryption_algorithm.dart';
import 'package:Kelivo/core/services/backup/backup_cancel_token.dart';
import 'package:Kelivo/core/services/backup/backup_encryption.dart';
import 'package:Kelivo/core/services/backup/backup_task_progress.dart';
import 'package:Kelivo/core/services/backup/backup_sodium.dart';

// Independently generated with Node/OpenSSL using each version's KDF and AEAD.
// Salt: 00..0f, nonce prefix: 10..17, AAD: 41-byte header + block index.
const _fixture =
    'S0VMSVZFTkMDAAECAwQFBgcICQoLDA0ODxAREhMUFRYXAAAAAAAAADCgtAt6fQD2nKDFYUlUjFwfeaU1Tj/XjKe+YCWkK3EzeoUGXgB9UQM4R1L83lOfeBuTfuXE43GvC2URkuLlWoh7';
const _legacyFixture =
    'S0VMSVZFTkMCAAECAwQFBgcICQoLDA0ODxAREhMUFRYXAAAAAAAAADDfv9sQMhLcGKdBs+O9GOv9+MuXeoLSOUhIh3sqp/OT1ePJ5gwXLAZaLMdjSR/ez4GfRT25MBu1ge4+HpO4y/WM';
const _chachaFixture =
    'S0VMSVZFTkMEAAECAwQFBgcICQoLDA0ODxAREhMUFRYXAAAAAAAAADCuDadTvdaZwBfCUhYH6pN7UnPPqpiuv+bYC+VnVUjPwnFtOpIjK2M4k4pIuloIY/eMV7+oMkW2ady5LVg4Oh68';
const _password = '  口令🔐\u0000 secret  ';

const _chunkSize = 1024 * 1024;

void main() {
  late Directory root;
  late File source;
  late File encrypted;
  late File restored;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('kelivo_crypto_test_');
    source = File('${root.path}/source.zip');
    encrypted = File('${root.path}/encrypted.kbackup');
    restored = File('${root.path}/restored.zip');
  });

  tearDown(() => root.delete(recursive: true));

  for (final fixture in [_legacyFixture, _fixture, _chachaFixture]) {
    test(
      'decrypts the independent version ${base64Decode(fixture)[8]} fixture',
      () async {
        await encrypted.writeAsBytes(base64Decode(fixture));
        expect(await BackupEncryption.isEncrypted(encrypted), isTrue);
        await BackupEncryption.decryptFile(
          source: encrypted,
          destination: restored,
          password: _password,
        );
        expect(
          await restored.readAsString(),
          'Kelivo encrypted backup\nAPI key and chat content',
        );
      },
    );
  }

  test('Android arm64 requires every extension used to build libsodium', () {
    const crypto = 0x78;
    expect(supportsBackupArm64Crypto(crypto), isTrue);
    expect(supportsBackupArm64Crypto(0), isFalse);
    for (final bit in [3, 4, 5, 6]) {
      expect(supportsBackupArm64Crypto(0xffff & ~(1 << bit)), isFalse);
    }
  });

  test(
    'software-only CPUs use the same verifier and authenticated archives',
    () async {
      addTearDown(() => BackupEncryption.debugDisableSodium = false);
      final verifier = await BackupEncryption.passwordVerifier(_password);
      BackupEncryption.debugDisableSodium = true;
      expect(
        await BackupEncryption.passwordVerifier(_password, existing: verifier),
        verifier,
      );
      final plain = utf8.encode(
        'Kelivo encrypted backup\nAPI key and chat content',
      );
      await source.writeAsBytes(plain);
      for (final entry in [
        (BackupEncryptionAlgorithm.aes256Gcm, _fixture),
        (BackupEncryptionAlgorithm.chacha20Poly1305, _chachaFixture),
      ]) {
        final (algorithm, fixture) = entry;
        final envelope = base64Decode(fixture);
        await encrypted.writeAsBytes(envelope);
        await BackupEncryption.decryptFile(
          source: encrypted,
          destination: restored,
          password: _password,
        );
        expect(await restored.readAsBytes(), plain);
        await restored.delete();
        envelope.last ^= 1;
        await encrypted.writeAsBytes(envelope);
        await expectLater(
          BackupEncryption.decryptFile(
            source: encrypted,
            destination: restored,
            password: _password,
          ),
          throwsA(isA<BackupDecryptionException>()),
        );
        expect(await restored.exists(), isFalse);
        await BackupEncryption.encryptFile(
          source: source,
          destination: encrypted,
          password: _password,
          algorithm: algorithm,
        );
        BackupEncryption.debugDisableSodium = false;
        await BackupEncryption.decryptFile(
          source: encrypted,
          destination: restored,
          password: _password,
        );
        expect(await restored.readAsBytes(), plain);
        BackupEncryption.debugDisableSodium = true;
      }
    },
  );

  for (final length in [
    0,
    1,
    16,
    17,
    _chunkSize - 1,
    _chunkSize,
    _chunkSize + 1,
    2 * _chunkSize + 17,
  ]) {
    test(
      'round trips $length bytes across cipher and I/O boundaries',
      () async {
        final bytes = List.generate(length, (i) => (i * 31 + 7) % 256);
        await source.writeAsBytes(bytes);
        for (final algorithm in BackupEncryptionAlgorithm.values) {
          final phases = <BackupPhase>{};
          await BackupEncryption.encryptFile(
            source: source,
            destination: encrypted,
            password: _password,
            algorithm: algorithm,
            onProgress: (progress) => phases.add(progress.phase),
          );
          final chunks = length == 0
              ? 1
              : (length + _chunkSize - 1) ~/ _chunkSize;
          expect(await encrypted.length(), 41 + length + chunks * 16);
          expect((await encrypted.readAsBytes())[8], algorithm.archiveVersion);
          expect(await BackupEncryption.isEncrypted(source), isFalse);
          await BackupEncryption.decryptFile(
            source: encrypted,
            destination: restored,
            password: _password,
          );
          expect(await restored.readAsBytes(), bytes);
          expect(phases, contains(BackupPhase.encrypting));
        }
      },
    );
  }

  for (final algorithm in BackupEncryptionAlgorithm.values) {
    test(
      'previous reader opens a new ${algorithm.standardName} export',
      () async {
        final plain = utf8.encode('export round trip ✓');
        await source.writeAsBytes(plain);
        await BackupEncryption.encryptFile(
          source: source,
          destination: encrypted,
          password: _password,
          algorithm: algorithm,
        );
        final envelope = await encrypted.readAsBytes();
        final header = Uint8List.sublistView(envelope, 0, 41);
        expect(header[8], algorithm.archiveVersion);
        expect(ByteData.sublistView(header).getUint64(33), plain.length);
        final kdf = Argon2BytesGenerator()
          ..init(
            Argon2Parameters(
              Argon2Parameters.ARGON2_id,
              header.sublist(9, 25),
              desiredKeyLength: 32,
              memory: 19 * 1024,
              iterations: 2,
              lanes: 1,
              version: Argon2Parameters.ARGON2_VERSION_13,
            ),
          );
        final key = kdf.process(utf8.encode(_password));
        final nonce = Uint8List(12)..setRange(0, 8, header, 25);
        final aad = Uint8List(45)..setRange(0, 41, header);
        final params = AEADParameters(KeyParameter(key), 128, nonce, aad);
        final ciphertext = Uint8List.sublistView(envelope, 41);
        if (algorithm == BackupEncryptionAlgorithm.aes256Gcm) {
          final cipher = GCMBlockCipher(AESEngine())..init(false, params);
          expect(cipher.process(ciphertext), plain);
        } else {
          final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
            ..init(false, params);
          final decoded = Uint8List(plain.length);
          final n = cipher.processBytes(
            ciphertext,
            0,
            ciphertext.length,
            decoded,
            0,
          );
          expect(n + cipher.doFinal(decoded, n), plain.length);
          expect(decoded, plain);
        }
      },
    );
  }

  test('each encryption uses a fresh salt and nonce', () async {
    await source.writeAsString('same secret');
    await BackupEncryption.encryptFile(
      source: source,
      destination: encrypted,
      password: _password,
    );
    await BackupEncryption.encryptFile(
      source: source,
      destination: restored,
      password: _password,
    );
    final first = await encrypted.readAsBytes();
    final second = await restored.readAsBytes();
    expect(first[8], 3);
    expect(first.sublist(9, 25), isNot(second.sublist(9, 25)));
    expect(first.sublist(25, 33), isNot(second.sublist(25, 33)));
  });

  for (final mutation in [
    'password',
    'version',
    'cipher',
    'salt',
    'nonce',
    'ciphertext',
    'tag',
    'truncate',
    'append',
  ]) {
    test('$mutation fails authentication and removes plaintext', () async {
      final bytes = base64Decode(_fixture).toList();
      switch (mutation) {
        case 'version':
          bytes[8] = 2;
        case 'cipher':
          bytes[8] = 4;
        case 'salt':
          bytes[9] ^= 1;
        case 'nonce':
          bytes[25] ^= 1;
        case 'ciphertext':
          bytes[44] ^= 1;
        case 'tag':
          bytes[bytes.length - 1] ^= 1;
        case 'truncate':
          bytes.removeLast();
        case 'append':
          bytes.add(0);
      }
      await encrypted.writeAsBytes(bytes);
      await expectLater(
        BackupEncryption.decryptFile(
          source: encrypted,
          destination: restored,
          password: mutation == 'password' ? 'wrong' : _password,
        ),
        mutation == 'truncate' || mutation == 'append'
            ? throwsFormatException
            : throwsA(isA<BackupDecryptionException>()),
      );
      expect(await restored.exists(), isFalse);
      expect(await encrypted.readAsBytes(), bytes);
    });
  }

  test(
    'rejects unsupported version and incomplete header before creating output',
    () async {
      for (final bytes in [
        base64Decode(_fixture)..[8] = 1,
        base64Decode(_fixture)..[8] = 5,
        base64Decode(_fixture)..[33] = 0x80,
        base64Decode(_fixture).sublist(0, 20),
      ]) {
        await encrypted.writeAsBytes(bytes);
        await expectLater(
          BackupEncryption.decryptFile(
            source: encrypted,
            destination: restored,
            password: _password,
          ),
          throwsFormatException,
        );
        expect(await restored.exists(), isFalse);
      }
    },
  );

  for (final vector in [
    (
      version: 2,
      key: '8187ee17dd32ce6139b1f78e5fe635ee15c7606fc9dc6fbb2032f166cdefc462',
      digest:
          'a5b7058125a1b6a5672389e32c12adf85709043b29579c3af02b467b87f1693d',
    ),
    (
      version: 3,
      key: '505e127f579263515448cbf900e8a19fa5d9a02373fac3dc86ff69632245e72a',
      digest:
          'e05b34579f3e53f830f2a6a405a297f510c5d962b7a8e29cbf17700757b64118',
    ),
    (
      version: 4,
      key: '505e127f579263515448cbf900e8a19fa5d9a02373fac3dc86ff69632245e72a',
      digest:
          '26692385a1be1f3272a86397836da128b86ac0d01d0114b15234b82d37acbf69',
    ),
  ]) {
    test(
      'v${vector.version} multi-chunk stream matches OpenSSL and rejects reorder and truncation',
      () async {
        final plaintext = Uint8List.fromList(
          List.generate(2 * _chunkSize + 17, (i) => (i * 31 + 7) % 256),
        );
        final header = base64Decode(
          'S0VMSVZFTkMCAAECAwQFBgcICQoLDA0ODxAREhMUFRYXAAAAAAAgABE=',
        )..[8] = vector.version;
        final keyHex = vector.key;
        final key = Uint8List.fromList([
          for (var i = 0; i < keyHex.length; i += 2)
            int.parse(keyHex.substring(i, i + 2), radix: 16),
        ]);
        final chunks = <Uint8List>[];
        for (var index = 0; index < 3; index++) {
          final nonce = Uint8List(12)..setRange(0, 8, header, 25);
          ByteData.sublistView(nonce).setUint32(8, index, Endian.big);
          final aad = Uint8List(45)..setRange(0, 41, header);
          ByteData.sublistView(aad).setUint32(41, index, Endian.big);
          final params = AEADParameters(KeyParameter(key), 128, nonce, aad);
          final plain = Uint8List.sublistView(
            plaintext,
            index * _chunkSize,
            index == 2 ? plaintext.length : (index + 1) * _chunkSize,
          );
          if (vector.version == 4) {
            final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
              ..init(true, params);
            final chunk = Uint8List(plain.length + 16);
            final n = cipher.processBytes(plain, 0, plain.length, chunk, 0);
            cipher.doFinal(chunk, n);
            chunks.add(chunk);
          } else {
            final cipher = GCMBlockCipher(AESEngine())..init(true, params);
            chunks.add(cipher.process(plain));
          }
        }
        final fixture = Uint8List.fromList([
          ...header,
          for (final chunk in chunks) ...chunk,
        ]);
        // Independent Node/OpenSSL digest of the complete three-chunk envelope.
        expect(crypto.sha256.convert(fixture).toString(), vector.digest);
        await encrypted.writeAsBytes(fixture);
        await BackupEncryption.decryptFile(
          source: encrypted,
          destination: restored,
          password: _password,
        );
        expect(await restored.readAsBytes(), plaintext);
        await restored.delete();
        final shortHeader = Uint8List.fromList(header);
        ByteData.sublistView(shortHeader).setUint64(33, _chunkSize, Endian.big);
        final corruptLast = Uint8List.fromList(chunks.last)..[0] ^= 1;
        for (final changed in [
          [...header, ...chunks[1], ...chunks[0], ...chunks[2]],
          [...header, ...chunks[0], ...chunks[0], ...chunks[2]],
          [...shortHeader, ...chunks[0]],
          [...header, ...chunks[0], ...chunks[1], ...corruptLast],
        ]) {
          await encrypted.writeAsBytes(changed);
          await expectLater(
            BackupEncryption.decryptFile(
              source: encrypted,
              destination: restored,
              password: _password,
            ),
            throwsA(isA<BackupDecryptionException>()),
          );
          expect(await restored.exists(), isFalse);
        }
      },
    );
  }

  test('a short last chunk leaves trailing bytes for the EOF check', () {
    final bytes = List<int>.generate(32, (i) => i);
    source.writeAsBytesSync(bytes);
    final input = source.openSync();
    addTearDown(input.closeSync);
    final buffer = Uint8List(32);
    BackupEncryption.readChunkInto(input, buffer, 17);
    expect(buffer.take(17), bytes.take(17));
    expect(input.positionSync(), 17);
    expect(input.readByteSync(), 17);
  });

  test('cancellation during key derivation never publishes output', () async {
    await source.writeAsString('secret');
    final token = BackupCancelToken();
    addTearDown(token.dispose);
    await expectLater(
      BackupEncryption.encryptFile(
        source: source,
        destination: encrypted,
        password: _password,
        cancelToken: token,
        onProgress: (_) => token.cancel(),
      ),
      throwsA(isA<BackupCancelledException>()),
    );
    expect(await encrypted.exists(), isFalse);
    expect(await source.readAsString(), 'secret');
  });
}
