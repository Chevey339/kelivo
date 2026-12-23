import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:Kelivo/core/services/backup/lan_sync.dart';

// Standalone socket check with synthetic payloads, not a database restore.
Future<void> main() async {
  final ip = (await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  )).expand((i) => i.addresses).firstWhere(isLanAddress);
  for (final scenario in [
    'exchange',
    'wrong key',
    'disconnect',
    'merge error',
  ]) {
    final dir = await Directory.systemTemp.createTemp('lan_test_');
    final sessions = [LanSync(), LanSync()];
    final ready = Completer<String>();
    final secrets = <int, String>{};
    final sizes = [1048579, 524291];
    var merges = 0;
    var errors = 0;
    Future<void> run(int side, LanInvite? invite) async {
      try {
        await sessions[side].run(
          host: side == 0 ? ip : null,
          join: invite,
          onInvite: ready.complete,
          exportEncrypted: (secret) async {
            secrets[side] = secret;
            return File('${dir.path}/$side').writeAsBytes(
              Uint8List(sizes[side])..fillRange(0, sizes[side], side + 1),
            );
          },
          mergeEncrypted: (file, secret) async {
            if (scenario == 'merge error' && side == 1) {
              throw const FormatException();
            }
            final bytes = await file.readAsBytes();
            if (secret != secrets[1 - side] ||
                secret == secrets[side] ||
                bytes.length != sizes[1 - side] ||
                bytes.any((v) => v != 2 - side)) {
              throw StateError('Bad transfer');
            }
            merges++;
          },
          releaseExport: (file) async {
            await file.delete();
          },
          onTransfer: () {
            if (side == 1 && scenario == 'disconnect') sessions[side].close();
          },
          onMerge: () {},
        );
      } catch (e) {
        errors++;
        if (scenario == 'exchange') rethrow;
      }
    }

    try {
      final server = run(0, null);
      var code = await ready.future.timeout(const Duration(seconds: 5));
      if (scenario == 'wrong key') {
        final i = code.lastIndexOf(':') + 1;
        code = code.replaceRange(i, i + 1, code[i] == 'A' ? 'B' : 'A');
      }
      await Future.wait([
        server,
        run(1, LanInvite.parse(code)),
      ]).timeout(const Duration(seconds: 15));
      if (errors != (scenario == 'exchange' ? 0 : 2) ||
          merges !=
              (scenario == 'exchange'
                  ? 2
                  : scenario == 'merge error'
                  ? 1
                  : 0) ||
          (scenario == 'wrong key' && secrets.isNotEmpty) ||
          !await dir.list().isEmpty) {
        throw StateError('$scenario: $errors errors $merges merges');
      }
      stdout.writeln('PASS $scenario');
    } finally {
      for (final s in sessions) {
        s.close();
      }
      await dir.delete(recursive: true);
    }
  }
}
