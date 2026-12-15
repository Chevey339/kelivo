import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:json_schema/json_schema.dart';
import 'package:path/path.dart' as p;

import '../../database/extension_entity_store.dart';
import 'plugin_archive.dart';
import 'plugin_data_store.dart';
import 'plugin_http.dart';
import 'plugin_manifest.dart';
import 'plugin_runtime.dart';
import 'plugin_snapshot.dart';

@immutable
class PluginInstallation {
  const PluginInstallation({
    required this.manifest,
    required this.enabled,
    required this.config,
    this.loadError,
  });

  final PluginManifest manifest;
  final bool enabled;
  final Map<String, dynamic> config;
  final String? loadError;

  static const Object _keepLoadError = Object();

  PluginInstallation copyWith({
    bool? enabled,
    Map<String, dynamic>? config,
    Object? loadError = _keepLoadError,
  }) {
    return PluginInstallation(
      manifest: manifest,
      enabled: enabled ?? this.enabled,
      config: config ?? this.config,
      loadError: identical(loadError, _keepLoadError)
          ? this.loadError
          : loadError as String?,
    );
  }
}

/// Owns plugin lifecycle. Every row is loaded and validated independently.
class PluginHostService extends ChangeNotifier {
  PluginHostService({
    required this.store,
    required this.rootDirectory,
    PluginRuntime? runtime,
    PluginHttpMediator? http,
  }) : _data = PluginDataStore(Directory(p.join(rootDirectory.path, 'data'))) {
    _runtime = runtime ?? PluginRuntime(host: _handleHostRequest);
    _http = http ?? PluginHttpMediator();
    loaded = _load();
  }

  static const int maxSourceBytes = 512 * 1024;
  final ExtensionEntityStore store;
  final Directory rootDirectory;
  final PluginDataStore _data;
  late final PluginRuntime _runtime;
  late final PluginHttpMediator _http;
  late final Future<void> loaded;
  final _plugins = <PluginInstallation>[];
  final _validating = <String>{};

  List<PluginInstallation> get plugins => List.unmodifiable(_plugins);

  PluginGenerationSnapshot snapshot({
    Set<String> reservedNames = const <String>{},
  }) {
    return PluginGenerationSnapshot(
      _plugins
          .where((item) => item.enabled && item.loadError == null)
          .map((item) => PluginSnapshotEntry(item.manifest)),
      reservedNames: reservedNames,
    );
  }

  Future<PluginImportPreview> previewImport(List<int> bytes) async =>
      previewPluginArchive(bytes);

  Future<PluginInstallation> install(PluginImportPreview preview) async {
    await loaded;
    final manifest = preview.manifest;
    if (_plugins.any((item) => item.manifest.id == manifest.id)) {
      throw StateError('Plugin ${manifest.id} is already installed.');
    }
    final installations = Directory(
      p.join(rootDirectory.path, 'installations'),
    );
    final target = Directory(p.join(installations.path, manifest.id));
    final staging = Directory(
      p.join(
        installations.path,
        '.${manifest.id}.${DateTime.now().microsecondsSinceEpoch}.staging',
      ),
    );
    var staged = false;
    var installed = false;
    await staging.create(recursive: true);
    try {
      for (final entry in preview.files.entries) {
        final destination = File(p.join(staging.path, p.fromUri(entry.key)));
        if (!p.isWithin(staging.path, destination.path)) {
          throw const FormatException(
            'Archive entry escapes the plugin directory.',
          );
        }
        await destination.parent.create(recursive: true);
        await destination.writeAsBytes(entry.value, flush: true);
      }
      await installations.create(recursive: true);
      if (await target.exists()) {
        throw StateError('Plugin directory already exists.');
      }
      await staging.rename(target.path);
      staged = true;
      final installation = PluginInstallation(
        manifest: manifest,
        enabled: false,
        config: Map<String, dynamic>.from(manifest.configDefaults),
      );
      await _persist(installation);
      installed = true;
      _plugins.add(installation);
      _sortPlugins();
      notifyListeners();
      return installation;
    } catch (_) {
      if (!staged && await staging.exists()) {
        await staging.delete(recursive: true);
      }
      if (staged && !installed && await target.exists()) {
        await target.delete(recursive: true);
      }
      rethrow;
    }
  }

  Future<void> setEnabled(String id, bool enabled) async {
    await loaded;
    final index = _indexOf(id);
    final current = _plugins[index];
    if (!enabled) {
      _plugins[index] = current.copyWith(enabled: false, loadError: null);
      await _persist(_plugins[index]);
      notifyListeners();
      return;
    }
    _validating.add(id);
    String? error;
    try {
      await _invokeRuntime(current, null, const <String, Object?>{});
    } catch (e) {
      error = e.toString();
    } finally {
      _validating.remove(id);
    }
    final updated = current.copyWith(enabled: error == null, loadError: error);
    _plugins[index] = updated;
    await _persist(updated);
    notifyListeners();
  }

  Future<void> updateConfig(String id, Map<String, dynamic> config) async {
    await loaded;
    final index = _indexOf(id);
    final current = _plugins[index];
    final schema = JsonSchema.create(current.manifest.configSchema);
    final validation = schema.validate(config);
    if (!validation.isValid) {
      throw FormatException(
        validation.errors.map((e) => e.toString()).join('; '),
      );
    }
    if (utf8.encode(jsonEncode(config)).length > 16 * 1024) {
      throw const FormatException('Plugin configuration exceeds 16 KiB.');
    }
    final updated = current.copyWith(
      config: Map<String, dynamic>.from(config),
      loadError: current.loadError,
    );
    _plugins[index] = updated;
    await _persist(updated);
    notifyListeners();
  }

  Future<void> uninstall(String id) async {
    await loaded;
    final index = _indexOf(id);
    final disabled = _plugins[index].copyWith(enabled: false, loadError: null);
    _plugins[index] = disabled;
    await _persist(disabled);
    notifyListeners();
    await Directory(
      p.join(rootDirectory.path, 'installations', id),
    ).delete(recursive: true);
    await _data.deleteNamespace(id);
    await store.delete(ExtensionEntityStore.kindPlugin, id);
    _plugins.removeAt(index);
    notifyListeners();
  }

  Future<Object?> invokeRoute(
    PluginToolRoute route,
    Map<String, dynamic> arguments,
  ) async {
    await loaded;
    final current = _plugins[_indexOf(route.manifest.id)];
    if (!current.enabled ||
        current.loadError != null ||
        current.manifest.version != route.manifest.version ||
        !current.manifest.tools.any(
          (tool) => tool.name == route.declaration.name,
        )) {
      throw StateError('Plugin tool is no longer enabled.');
    }
    return _invokeRuntime(current, route.declaration.name, arguments);
  }

  Future<PluginRuntimeResult> _invokeRuntime(
    PluginInstallation installation,
    String? toolName,
    Map<String, Object?> arguments,
  ) async {
    final id = installation.manifest.id;
    final sourceFile = File(
      p.join(
        rootDirectory.path,
        'installations',
        id,
        p.fromUri(installation.manifest.entry),
      ),
    );
    if (await sourceFile.length() > maxSourceBytes) {
      throw StateError('Plugin entry exceeds 512 KiB.');
    }
    return _runtime.invoke(
      PluginRuntimeRequest(
        pluginId: id,
        source: await sourceFile.readAsString(),
        toolName: toolName,
        arguments: arguments,
        config: installation.config,
        tools: installation.manifest.tools.map((tool) => tool.name).toSet(),
      ),
    );
  }

  Future<Object?> _handleHostRequest(PluginHostRequest request) async {
    final installation = _plugins
        .where((item) => item.manifest.id == request.pluginId)
        .firstOrNull;
    if (installation == null ||
        (!installation.enabled && !_validating.contains(request.pluginId))) {
      throw StateError('Plugin host access is disabled.');
    }
    final args = request.arguments;
    String requireString(String name) {
      final value = args[name];
      if (value is! String || value.isEmpty) {
        throw ArgumentError('Plugin host argument "$name" must be a string.');
      }
      return value;
    }

    String? optionalString(String name) {
      final value = args[name];
      if (value == null) return null;
      if (value is! String) {
        throw ArgumentError('Plugin host argument "$name" must be a string.');
      }
      return value;
    }

    switch (request.method) {
      case 'storage.get':
        return _data.get(request.pluginId, requireString('key'));
      case 'storage.set':
        await _data.set(request.pluginId, requireString('key'), args['value']);
        return null;
      case 'storage.delete':
        await _data.delete(request.pluginId, requireString('key'));
        return null;
      case 'http.fetch':
        final rawHeaders = args['headers'];
        if (rawHeaders != null && rawHeaders is! Map) {
          throw ArgumentError(
            'Plugin host argument "headers" must be an object.',
          );
        }
        final response = await _http.fetch(
          pluginId: request.pluginId,
          permissions: [
            for (final permission in installation.manifest.httpPermissions)
              permission.origin
                  .replace(path: permission.path ?? '/')
                  .toString(),
          ],
          method: optionalString('method') ?? 'GET',
          uri: Uri.parse(requireString('url')),
          headers: ((rawHeaders as Map?) ?? const {}).map(
            (key, value) => MapEntry(key, value.toString()),
          ),
          body: optionalString('body'),
        );
        return {
          'status': response.status,
          'headers': response.headers,
          'body': response.body,
          'url': response.finalUri.toString(),
        };
      default:
        throw ArgumentError('Unknown plugin host method: ${request.method}');
    }
  }

  Future<void> _load() async {
    final rows = await store.listByKind(ExtensionEntityStore.kindPlugin);
    for (final row in rows) {
      PluginInstallation? installation;
      try {
        final manifest = PluginManifest.fromJson(
          row.payload['manifest'] as Map<String, Object?>,
        );
        installation = PluginInstallation(
          manifest: manifest,
          enabled: row.payload['enabled'] == true,
          loadError: row.payload['loadError'] as String?,
          config: Map<String, dynamic>.from(
            row.payload['config'] as Map? ?? manifest.configDefaults,
          ),
        );
        _plugins.add(installation);
      } catch (e) {
        debugPrint('Ignoring malformed plugin row ${row.id}: $e');
        continue;
      }
    }
    _sortPlugins();
    for (var index = 0; index < _plugins.length; index++) {
      final current = _plugins[index];
      if (!current.enabled) continue;
      _validating.add(current.manifest.id);
      try {
        await _invokeRuntime(current, null, const <String, Object?>{});
      } catch (e) {
        _plugins[index] = current.copyWith(
          enabled: false,
          loadError: e.toString(),
        );
        await _persist(_plugins[index]);
      } finally {
        _validating.remove(current.manifest.id);
      }
    }
    notifyListeners();
  }

  Future<void> _persist(PluginInstallation installation) {
    return store.upsert(
      ExtensionEntityStore.kindPlugin,
      installation.manifest.id,
      {
        'manifest': installation.manifest.toJson(),
        'enabled': installation.enabled,
        'config': installation.config,
        if (installation.loadError != null) 'loadError': installation.loadError,
      },
    );
  }

  int _indexOf(String id) {
    final index = _plugins.indexWhere((item) => item.manifest.id == id);
    if (index < 0) throw StateError('Plugin $id is not installed.');
    return index;
  }

  void _sortPlugins() =>
      _plugins.sort((a, b) => a.manifest.id.compareTo(b.manifest.id));
}
