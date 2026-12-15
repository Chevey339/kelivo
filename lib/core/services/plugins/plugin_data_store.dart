import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// JSON-file storage with one namespace and one bounded file per plugin.
class PluginDataStore {
  PluginDataStore(this.rootDirectory);

  static const int maxKeys = 512;
  static const int maxValueBytes = 64 * 1024;
  static const int maxNamespaceBytes = 1024 * 1024;
  final Directory rootDirectory;
  final _writes = <String, Future<void>>{};

  File _file(String pluginId) =>
      File(p.join(rootDirectory.path, '$pluginId.json'));

  Future<Map<String, Object?>> read(String pluginId) async {
    final file = _file(pluginId);
    if (!await file.exists()) return <String, Object?>{};
    if (await file.length() > maxNamespaceBytes) {
      throw const FormatException(
        'Plugin data namespace exceeds its size limit.',
      );
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Plugin data namespace is invalid.');
    }
    return decoded;
  }

  Future<Object?> get(String pluginId, String key) async =>
      (await read(pluginId))[_checkedKey(key)];

  Future<void> set(String pluginId, String key, Object? value) {
    return _serialized(pluginId, () async {
      final checkedKey = _checkedKey(key);
      final encodedValue = jsonEncode(value);
      if (utf8.encode(encodedValue).length > maxValueBytes) {
        throw ArgumentError.value(value, 'value', 'Value exceeds 64 KiB.');
      }
      final values = await read(pluginId);
      if (!values.containsKey(checkedKey) && values.length >= maxKeys) {
        throw StateError('Plugin data namespace exceeds 512 keys.');
      }
      values[checkedKey] = value;
      await _write(pluginId, values);
    });
  }

  Future<void> delete(String pluginId, String key) {
    return _serialized(pluginId, () async {
      final values = await read(pluginId);
      values.remove(_checkedKey(key));
      await _write(pluginId, values);
    });
  }

  Future<void> deleteNamespace(String pluginId) async {
    final file = _file(pluginId);
    if (await file.exists()) await file.delete();
  }

  String _checkedKey(String key) {
    if (key.isEmpty || key.length > 128 || key.contains('\u0000')) {
      throw ArgumentError.value(key, 'key', 'Invalid plugin data key.');
    }
    return key;
  }

  Future<void> _write(String pluginId, Map<String, Object?> values) async {
    final encoded = jsonEncode(values);
    if (utf8.encode(encoded).length > maxNamespaceBytes) {
      throw StateError('Plugin data namespace exceeds 1 MiB.');
    }
    await rootDirectory.create(recursive: true);
    final file = _file(pluginId);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(encoded, flush: true);
    await temporary.rename(file.path);
  }

  Future<void> _serialized(String pluginId, Future<void> Function() action) {
    final previous = _writes[pluginId] ?? Future<void>.value();
    final next = previous.catchError((_) {}).then((_) => action());
    _writes[pluginId] = next;
    return next.whenComplete(() {
      if (identical(_writes[pluginId], next)) _writes.remove(pluginId);
    });
  }
}
