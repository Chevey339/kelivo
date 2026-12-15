import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_archive.dart';
import 'package:Kelivo/core/services/plugins/plugin_manifest.dart';

void main() {
  group('previewPluginArchive', () {
    test('returns a manifest and safe in-memory root-relative files', () {
      final preview = previewPluginArchive(
        _zip([
          ArchiveFile.directory('lib/'),
          ..._validFiles(),
          ArchiveFile.string('assets/help.txt', 'read me'),
        ]),
      );

      expect(preview.manifest.id, 'com.example.hello');
      expect(preview.files.keys, containsAll(['manifest.json', 'lib/main.js']));
      expect(utf8.decode(preview.files['lib/main.js']!), 'export default 1;');
      expect(preview.files.containsKey('lib/'), isFalse);
      expect(() => preview.files['other'] = const [], throwsUnsupportedError);
      expect(
        () => preview.files['lib/main.js']!.add(0),
        throwsUnsupportedError,
      );
    });

    test('rejects non-ZIP data and missing or nested manifests', () {
      expect(() => previewPluginArchive([1, 2, 3, 4]), _hasField('archive'));
      expect(
        () => previewPluginArchive(
          _zip([ArchiveFile.string('lib/main.js', 'export default 1;')]),
        ),
        _hasField('manifest.json'),
      );
      expect(
        () => previewPluginArchive(
          _zip([
            ArchiveFile.string('nested/manifest.json', _manifest()),
            ArchiveFile.string('lib/main.js', 'export default 1;'),
          ]),
        ),
        _hasField('manifest.json'),
      );
    });

    test('rejects a manifest entry missing from the archive', () {
      expect(
        () => previewPluginArchive(
          _zip([ArchiveFile.string('manifest.json', _manifest())]),
        ),
        _hasField('entry'),
      );
    });

    test('rejects absolute, traversing, backslash, NUL, and dot paths', () {
      for (final path in [
        '/absolute.js',
        '../escape.js',
        'lib/../../escape.js',
        r'lib\escape.js',
        'bad\u0000name.js',
        './lib/main.js',
        'lib//main.js',
      ]) {
        expect(
          () => previewPluginArchive(
            _zip([..._validFiles(), ArchiveFile.string(path, 'bad')]),
          ),
          _hasFieldContaining('name'),
          reason: path,
        );
      }
    });

    test('rejects case collisions and duplicate paths', () {
      for (final paths in [
        ['lib/main.js', 'lib/MAIN.JS'],
        ['lib/main.js', 'lib/main.js'],
      ]) {
        expect(
          () => previewPluginArchive(
            _zip([
              ArchiveFile.string('manifest.json', _manifest()),
              for (final path in paths) ArchiveFile.string(path, 'content'),
            ]),
          ),
          _hasFieldContaining('name'),
        );
      }
    });

    test('rejects encrypted entries before previewing them', () {
      final bytes = _zip(_validFiles());
      _setEncrypted(bytes, 'lib/main.js');
      expect(() => previewPluginArchive(bytes), _hasFieldContaining('entries'));
    });

    test('rejects symbolic links', () {
      final link = ArchiveFile.string('link.js', 'lib/main.js')
        ..mode = 0xa1ff
        ..symbolicLink = 'lib/main.js';
      final bytes = _zip([..._validFiles(), link]);
      _markUnixEntries(bytes);
      expect(() => previewPluginArchive(bytes), _hasFieldContaining('entries'));
    });

    test('enforces entry count, individual size, and total size', () {
      expect(
        () => previewPluginArchive(
          _zip([
            ..._validFiles(),
            for (var index = 0; index < pluginArchiveMaxEntries - 1; index++)
              ArchiveFile.noData('extra/$index'),
          ]),
        ),
        _hasField('archive.entries'),
      );

      expect(
        () => previewPluginArchive(
          _zip([
            ..._validFiles(),
            ArchiveFile.noCompress(
              'large.bin',
              pluginArchiveMaxFileBytes + 1,
              Uint8List(pluginArchiveMaxFileBytes + 1),
            ),
          ]),
        ),
        _hasFieldContaining('size'),
      );

      expect(
        () => previewPluginArchive(
          _zip([
            ..._validFiles(),
            for (var index = 0; index < 9; index++)
              ArchiveFile.noCompress(
                'large/$index.bin',
                pluginArchiveMaxFileBytes,
                Uint8List(pluginArchiveMaxFileBytes),
              ),
          ]),
        ),
        _hasField('archive.totalSize'),
      );
    });

    test('rejects excessive compression ratios', () {
      expect(
        () => previewPluginArchive(
          _zip([
            ..._validFiles(),
            ArchiveFile.bytes('zeros.bin', Uint8List(512 * 1024)),
          ]),
        ),
        _hasFieldContaining('size'),
      );
    });

    test('rejects false declared sizes and CRC mismatches', () {
      final wrongSize = _zip(_validFiles());
      _patchCentralUint32(wrongSize, 'lib/main.js', 24, 8);
      expect(
        () => previewPluginArchive(wrongSize),
        _hasFieldContaining('lib/main.js'),
      );

      final wrongCrc = _zip(_validFiles());
      _patchCentralUint32(wrongCrc, 'lib/main.js', 16, 0x12345678);
      expect(
        () => previewPluginArchive(wrongCrc),
        _hasFieldContaining('lib/main.js'),
      );
    });
  });
}

String _manifest() => jsonEncode({
  'schemaVersion': 1,
  'id': 'com.example.hello',
  'version': '1.0.0',
  'name': 'Hello',
  'description': 'Archive test fixture',
  'entry': 'lib/main.js',
});

List<ArchiveFile> _validFiles() => [
  ArchiveFile.string('manifest.json', _manifest()),
  ArchiveFile.string('lib/main.js', 'export default 1;'),
];

Uint8List _zip(List<ArchiveFile> files) {
  final archive = Archive();
  for (final file in files) {
    archive.addFile(file);
  }
  return ZipEncoder().encodeBytes(archive);
}

Matcher _hasField(String field) => throwsA(
  isA<PluginFormatException>().having((error) => error.field, 'field', field),
);

Matcher _hasFieldContaining(String fragment) => throwsA(
  isA<PluginFormatException>().having(
    (error) => error.field,
    'field',
    contains(fragment),
  ),
);

void _setEncrypted(Uint8List bytes, String name) {
  _patchLocalUint16(bytes, name, 6, 1);
  _patchCentralUint16(bytes, name, 8, 1);
}

void _markUnixEntries(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  for (var offset = 0; offset + 46 <= bytes.length; offset++) {
    if (data.getUint32(offset, Endian.little) == 0x02014b50) {
      data.setUint8(offset + 5, 3);
    }
  }
}

void _patchCentralUint32(
  Uint8List bytes,
  String name,
  int fieldOffset,
  int value,
) {
  _patchCentral(bytes, name, (data, offset) {
    data.setUint32(offset + fieldOffset, value, Endian.little);
  });
}

void _patchCentralUint16(
  Uint8List bytes,
  String name,
  int fieldOffset,
  int value,
) {
  _patchCentral(bytes, name, (data, offset) {
    data.setUint16(offset + fieldOffset, value, Endian.little);
  });
}

void _patchCentral(
  Uint8List bytes,
  String name,
  void Function(ByteData data, int offset) patch,
) {
  final data = ByteData.sublistView(bytes);
  for (var offset = 0; offset + 46 <= bytes.length; offset++) {
    if (data.getUint32(offset, Endian.little) != 0x02014b50) continue;
    final length = data.getUint16(offset + 28, Endian.little);
    if (utf8.decode(bytes.sublist(offset + 46, offset + 46 + length)) == name) {
      patch(data, offset);
      return;
    }
  }
  fail('Missing central-directory entry: $name');
}

void _patchLocalUint16(
  Uint8List bytes,
  String name,
  int fieldOffset,
  int value,
) {
  final data = ByteData.sublistView(bytes);
  for (var offset = 0; offset + 30 <= bytes.length; offset++) {
    if (data.getUint32(offset, Endian.little) != 0x04034b50) continue;
    final length = data.getUint16(offset + 26, Endian.little);
    if (utf8.decode(bytes.sublist(offset + 30, offset + 30 + length)) == name) {
      data.setUint16(offset + fieldOffset, value, Endian.little);
      return;
    }
  }
  fail('Missing local entry: $name');
}
