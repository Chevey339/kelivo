import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_data_store.dart';

void main() {
  late Directory root;
  late PluginDataStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('kelivo-plugin-data-');
    store = PluginDataStore(root);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  group('PluginDataStore', () {
    test('separates namespaces and persists values across instances', () async {
      await store.set('alpha', 'shared', {'value': 1});
      await store.set('beta', 'shared', {'value': 2});

      final restarted = PluginDataStore(root);
      expect(await restarted.get('alpha', 'shared'), {'value': 1});
      expect(await restarted.get('beta', 'shared'), {'value': 2});
      expect(await restarted.read('alpha'), {
        'shared': {'value': 1},
      });
      expect(File('${root.path}/alpha.json.tmp').existsSync(), isFalse);
      expect(jsonDecode(await File('${root.path}/alpha.json').readAsString()), {
        'shared': {'value': 1},
      });
    });

    test('returns an empty namespace and null for missing data', () async {
      expect(await store.read('missing'), isEmpty);
      expect(await store.get('missing', 'key'), isNull);
      await store.set('alpha', 'present', null);
      expect(await store.get('alpha', 'absent'), isNull);
    });

    test('round-trips deeply nested JSON and rejects cycles', () async {
      Object? nested = {'leaf': true};
      for (var depth = 0; depth < 64; depth++) {
        nested = {'child': nested};
      }
      await store.set('alpha', 'deep', nested);
      expect(await store.get('alpha', 'deep'), nested);

      final cyclic = <String, Object?>{};
      cyclic['self'] = cyclic;
      await expectLater(
        store.set('alpha', 'cyclic', cyclic),
        throwsA(isA<JsonCyclicError>()),
      );
      expect(await store.get('alpha', 'cyclic'), isNull);
    });

    test('validates empty, long, and NUL-containing keys', () async {
      for (final key in ['', 'x' * 129, 'bad\u0000key']) {
        await expectLater(store.set('alpha', key, 1), throwsArgumentError);
        await expectLater(store.get('alpha', key), throwsArgumentError);
      }
      await store.set('alpha', 'x' * 128, 1);
      expect(await store.get('alpha', 'x' * 128), 1);
    });

    test('enforces UTF-8 value size without damaging existing data', () async {
      await store.set('alpha', 'stable', 'old');
      final file = File('${root.path}/alpha.json');
      final before = await file.readAsBytes();

      await expectLater(
        store.set('alpha', 'large', 'é' * PluginDataStore.maxValueBytes),
        throwsArgumentError,
      );
      expect(await file.readAsBytes(), before);
      expect(await store.get('alpha', 'stable'), 'old');
      expect(File('${file.path}.tmp').existsSync(), isFalse);
    });

    test('enforces the key count while allowing replacement', () async {
      for (var index = 0; index < PluginDataStore.maxKeys; index++) {
        await store.set('alpha', 'key-$index', index);
      }
      await expectLater(store.set('alpha', 'extra', 1), throwsStateError);
      await store.set('alpha', 'key-0', 'updated');
      expect(await store.get('alpha', 'key-0'), 'updated');
      expect((await store.read('alpha')).length, PluginDataStore.maxKeys);
    });

    test('enforces namespace size and leaves the last complete file', () async {
      final value = 'x' * (PluginDataStore.maxValueBytes - 1024);
      for (var index = 0; index < 16; index++) {
        await store.set('alpha', 'key-$index', value);
      }
      final file = File('${root.path}/alpha.json');
      final before = await file.readAsBytes();
      await expectLater(
        store.set('alpha', 'overflow', value),
        throwsStateError,
      );
      expect(await file.readAsBytes(), before);
      expect(jsonDecode(await file.readAsString()), hasLength(16));
      expect(File('${file.path}.tmp').existsSync(), isFalse);
    });

    test(
      'namespace deletion is idempotent and preserves other plugins',
      () async {
        await store.set('alpha', 'key', 1);
        await store.set('beta', 'key', 2);
        await store.deleteNamespace('alpha');
        await store.deleteNamespace('alpha');
        expect(await store.read('alpha'), isEmpty);
        expect(await store.get('beta', 'key'), 2);
      },
    );
  });
}
