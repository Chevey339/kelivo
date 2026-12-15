import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/extension_entity_store.dart';
import 'package:Kelivo/core/services/plugins/plugin_host_service.dart';
import 'package:Kelivo/core/services/plugins/plugin_snapshot.dart';

String _manifest({bool broken = false}) => jsonEncode({
  'schemaVersion': 1,
  'id': 'com.example.hello',
  'version': '1.0.0',
  'name': 'Hello',
  'description': 'Host test fixture',
  'entry': 'lib/main.js',
  'tools': [
    {
      'name': 'greet',
      'description': 'Greet someone.',
      'inputSchema': {
        'type': 'object',
        'properties': {
          'who': {'type': 'string'},
        },
        'required': ['who'],
        'additionalProperties': false,
      },
    },
  ],
  if (broken)
    'configSchema': {
      'type': 'object',
      'properties': {
        'count': {'type': 'string'},
      },
    },
  'configDefaults': broken ? {'count': 1} : <String, Object?>{},
});

const _source =
    "globalThis.exports = { tools: { greet(args) { return 'hi ' + args.who; } } };";

Uint8List _zip(String source, {bool broken = false}) {
  final archive = Archive()
    ..addFile(ArchiveFile.string('manifest.json', _manifest(broken: broken)))
    ..addFile(ArchiveFile.string('lib/main.js', source));
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  late AppDatabase database;
  late ExtensionEntityStore store;
  late Directory tmp;
  late Directory root;
  late PluginHostService service;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    store = ExtensionEntityStore(database);
    await database.customSelect('SELECT 1;').getSingle();
    tmp = await Directory.systemTemp.createTemp('kelivo_plugins_');
    root = Directory(p.join(tmp.path, 'plugins'));
    service = PluginHostService(store: store, rootDirectory: root);
    await service.loaded;
  });

  tearDown(() async {
    service.dispose();
    await database.close();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test(
    'installs disabled, enables, dispatches and round-trips restart',
    () async {
      final preview = await service.previewImport(_zip(_source));
      final installed = await service.install(preview);
      expect(installed.enabled, isFalse);
      expect(service.snapshot().routes, isEmpty);

      await service.setEnabled('com.example.hello', true);
      expect(service.plugins.single.enabled, isTrue);
      expect(service.plugins.single.loadError, isNull);

      final route = service.snapshot().route('plugin_com_example_hello__greet');
      expect(route, isNotNull);
      expect(await service.invokeRoute(route!, {'who': 'Ada'}), 'hi Ada');

      await service.updateConfig('com.example.hello', {});
      await service.setEnabled('com.example.hello', false);
      expect(
        await store.listByKind(ExtensionEntityStore.kindPlugin),
        hasLength(1),
      );

      final restarted = PluginHostService(store: store, rootDirectory: root);
      await restarted.loaded;
      expect(restarted.plugins.single.manifest.id, 'com.example.hello');
      expect(restarted.plugins.single.enabled, isFalse);
      restarted.dispose();
    },
  );

  test(
    'broken activation stays disabled with loadError, others unaffected',
    () async {
      final preview = await service.previewImport(
        _zip('throw new Error("boom");'),
      );
      await service.install(preview);
      await service.setEnabled('com.example.hello', true);

      final item = service.plugins.single;
      expect(item.enabled, isFalse);
      expect(item.loadError, isNotNull);
      expect(service.snapshot().routes, isEmpty);
    },
  );

  test('invokeRoute rejects disabled plugins and stale routes', () async {
    final preview = await service.previewImport(_zip(_source));
    await service.install(preview);
    final stale = PluginToolRoute(
      manifest: service.plugins.single.manifest,
      declaration: service.plugins.single.manifest.tools.single,
    );
    expect(() => service.invokeRoute(stale, {'who': 'Ada'}), throwsA(anything));
  });

  test('uninstall removes row, files and data', () async {
    final preview = await service.previewImport(_zip(_source));
    await service.install(preview);
    await service.uninstall('com.example.hello');

    expect(service.plugins, isEmpty);
    expect(await store.listByKind(ExtensionEntityStore.kindPlugin), isEmpty);
    expect(
      await Directory(
        p.join(root.path, 'installations', 'com.example.hello'),
      ).exists(),
      isFalse,
    );
  });

  test('duplicate install is rejected', () async {
    final preview = await service.previewImport(_zip(_source));
    await service.install(preview);
    expect(() => service.install(preview), throwsA(anything));
  });
}
