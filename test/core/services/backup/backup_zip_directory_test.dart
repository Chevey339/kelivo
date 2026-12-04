import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:chinese_codec/chinese_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/core/services/backup/backup_zip_directory.dart';

// Use a byte-preserving filename codec to put several encodings in one ZIP.
ArchiveFile _member(List<int> name) =>
    ArchiveFile.string(latin1.decode(name), 'content');

BackupZipDirectory _read(Archive archive) => BackupZipDirectory.read(
  InputMemoryStream(ZipEncoder(filenameEncoding: latin1).encodeBytes(archive)),
);

void main() {
  test('uses the Info-ZIP Unicode Path only for its original name bytes', () {
    final rawName = gbk.encode('月记.md');
    const renamed = '手动改名.md';
    final unicode = utf8.encode(renamed);
    for (final stale in [false, true]) {
      final extra = OutputMemoryStream()
        ..writeUint16(0x7075)
        ..writeUint16(5 + unicode.length)
        ..writeByte(1)
        ..writeUint32(getCrc32(rawName) ^ (stale ? 1 : 0))
        ..writeBytes(unicode);
      final member = _member(rawName)
        ..comment = latin1.decode(extra.getBytes());
      final bytes = ZipEncoder(
        filenameEncoding: latin1,
      ).encodeBytes(Archive()..add(member));
      // The central header stores name, extra and comment consecutively. Move
      // the comment bytes into the extra field without moving the ZIP data.
      final central = (ZipDirectory()..read(InputMemoryStream(bytes)))
          .centralDirectoryOffset;
      final fields = ByteData.sublistView(bytes);
      fields.setUint16(central + 30, extra.length, Endian.little);
      fields.setUint16(central + 32, 0, Endian.little);

      final zip = BackupZipDirectory.read(InputMemoryStream(bytes));
      expect(
        zip.files.single.filename,
        stale ? latin1.decode(rawName) : renamed,
      );
    }
  });

  test('a known directory identifies GBK when every file was renamed', () {
    const folder = 'workspaces/w/files/猫'; // C3 A8 is also UTF-8 for è.
    final root = Directory.systemTemp.createTempSync('kelivo_zip_names_');
    addTearDown(() => root.deleteSync(recursive: true));
    final manifest = File('${root.path}/manifest.json')
      ..writeAsStringSync(
        jsonEncode({
          'entries': {'$folder/old.txt': {}},
        }),
      );
    final members = Archive()
      ..add(_member(gbk.encode('$folder/new.txt')))
      ..add(_member([...gbk.encode('$folder/'), ...utf8.encode('é.md')]));

    final zip = _read(members)..resolveGbkNames(manifest);
    expect(zip.files.map((file) => file.filename), [
      '$folder/new.txt',
      '$folder/é.md',
    ]);
  });

  test('uses manifest evidence for GBK and preserves other unmarked names', () {
    final root = Directory.systemTemp.createTempSync('kelivo_zip_names_');
    addTearDown(() => root.deleteSync(recursive: true));
    final manifest = File('${root.path}/manifest.json');
    const known = 'workspaces/w/书.md';
    const added = 'workspaces/w/月记.md';
    const utf8Name = 'workspaces/w/é.md'; // C3 A9 is also valid GBK.
    const latinName = 'workspaces/w/ça.md';
    final members = Archive()
      ..add(_member(gbk.encode(added)))
      ..add(_member(utf8.encode(utf8Name)))
      ..add(_member(latin1.encode(latinName)))
      ..add(_member(gbk.encode(known)));
    final zip = _read(members);
    manifest.writeAsStringSync(
      jsonEncode({
        'entries': {latinName: {}},
      }),
    );
    zip.resolveGbkNames(manifest);
    expect(zip.files.first.filename, latin1.decode(gbk.encode(added)));

    manifest.writeAsStringSync(
      jsonEncode({
        'entries': {known: {}, latinName: {}},
      }),
    );
    zip.resolveGbkNames(manifest);
    expect(zip.files.map((f) => f.filename), [
      added,
      utf8Name,
      latinName,
      known,
    ]);
  });
}
