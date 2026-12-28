import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/models/backup_encryption_algorithm.dart';
import 'package:Kelivo/core/services/backup/backup_encryption.dart';
import 'package:Kelivo/core/services/backup/lan_sync.dart';

void main() {
  test('Reject malformed and non-LAN invitations', () {
    final key = base64Url.encode(Uint8List(32));
    for (final address in [
      'example.org',
      '127.0.0.1',
      '172.32.0.1',
      '::1',
      '192.168.2.1:1',
    ]) {
      expect(
        () => LanInvite.parse('KLAN1:$address:45000:$key'),
        throwsFormatException,
      );
    }
    expect(
      () => LanInvite.parse('KLAN1:192.168.2.1:45000:short'),
      throwsFormatException,
    );
  });

  test(
    'Exchange authenticated Kelivo archives across chunk boundaries',
    () async {
      final addresses = (await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )).expand((i) => i.addresses).where(isLanAddress);
      if (addresses.isEmpty) {
        markTestSkipped('No private IPv4 interface');
        return;
      }
      final temp = await Directory.systemTemp.createTemp(
        'kelivo_encrypted_test_',
      );
      final peers = [LanSync(), LanSync()];
      final ready = Completer<String>();
      final restored = <int>{};
      final progress = [<int>[], <int>[]];
      final previous = BackupEncryption.debugDisableSodium;
      BackupEncryption.debugDisableSodium = true;
      addTearDown(() async {
        BackupEncryption.debugDisableSodium = previous;
        for (final peer in peers) {
          peer.close();
        }
        await temp.delete(recursive: true);
      });
      final payloads = [
        Uint8List(1048577)..fillRange(0, 1048577, 42),
        utf8.encode('Kelivo · 测试消息'),
      ];
      Future<void> run(int side, LanInvite? join) => peers[side].run(
        host: side == 0 ? addresses.first : null,
        join: join,
        onInvite: ready.complete,
        exportEncrypted: (password) async {
          final source = await File(
            '${temp.path}/source$side',
          ).writeAsBytes(payloads[side]);
          final out = File('${temp.path}/export$side.kbackup');
          await BackupEncryption.encryptFile(
            source: source,
            destination: out,
            password: password,
            algorithm: BackupEncryptionAlgorithm.values[side],
          );
          return out;
        },
        mergeEncrypted: (file, password) async {
          expect(await BackupEncryption.isEncrypted(file), isTrue);
          final dest = File('${temp.path}/restored$side');
          await BackupEncryption.decryptFile(
            source: file,
            destination: dest,
            password: password,
          );
          expect(await dest.readAsBytes(), orderedEquals(payloads[1 - side]));
          restored.add(side);
        },
        releaseExport: (file) async {
          await file.delete();
        },
        onMerge: () {},
        onTransfer: () {},
        onProgress: progress[side].add,
      );
      await Future.wait([
        run(0, null),
        ready.future.then((code) => run(1, LanInvite.parse(code))),
      ]);
      expect(restored, {0, 1});
      for (final values in progress) {
        expect(values.first, 0);
        expect(values.last, 100);
        expect(values.length, greaterThan(2));
        expect(values, orderedEquals(values.toSet().toList()..sort()));
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
