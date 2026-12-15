import 'dart:convert';

import 'package:json_schema/json_schema.dart';

const int pluginManifestMaxNameLength = 100;
const int pluginManifestMaxDescriptionLength = 1000;
const int pluginManifestMaxSystemPromptLength = 20000;

final RegExp _pluginIdPattern = RegExp(
  r'^[a-z][a-z0-9-]*(?:\.[a-z][a-z0-9-]*)+$',
);
final RegExp _pluginToolNamePattern = RegExp(
  r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$',
);
final RegExp _semverPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)'
  r'(?:-(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)'
  r'(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*)?'
  r'(?:\+[0-9a-zA-Z-]+(?:\.[0-9a-zA-Z-]+)*)?$',
);

class PluginFormatException implements FormatException {
  const PluginFormatException(this.field, this.message, [this.source]);

  final String field;

  @override
  final String message;

  @override
  final Object? source;

  @override
  int? get offset => null;

  @override
  String toString() => 'PluginFormatException($field): $message';
}

String qualifiedPluginToolName(String pluginId, String toolName) =>
    'plugin_${pluginId.replaceAll(RegExp(r'[.-]'), '_')}__$toolName';

class PluginToolDeclaration {
  PluginToolDeclaration({
    required this.name,
    required this.description,
    required Map<String, Object?> inputSchema,
  }) : inputSchema = Map.unmodifiable(inputSchema);

  factory PluginToolDeclaration.fromJson(
    Map<String, Object?> json, {
    required String field,
  }) {
    _rejectUnknownKeys(json, const {
      'name',
      'description',
      'inputSchema',
    }, field);
    final name = _requiredString(json, 'name', '$field.name', 64);
    if (!_pluginToolNamePattern.hasMatch(name)) {
      throw PluginFormatException(
        '$field.name',
        'must be lowercase snake_case and start with a letter',
      );
    }
    final description = _requiredString(
      json,
      'description',
      '$field.description',
      pluginManifestMaxDescriptionLength,
    );
    final schema = _requiredMap(json, 'inputSchema', '$field.inputSchema');
    _validateObjectSchema(schema, '$field.inputSchema');
    return PluginToolDeclaration(
      name: name,
      description: description,
      inputSchema: schema,
    );
  }

  final String name;
  final String description;
  final Map<String, Object?> inputSchema;

  Map<String, Object?> toJson() => {
    'name': name,
    'description': description,
    'inputSchema': inputSchema,
  };
}

class PluginHttpPermission {
  const PluginHttpPermission({required this.origin, this.path});

  factory PluginHttpPermission.fromJson(
    Map<String, Object?> json, {
    required String field,
  }) {
    _rejectUnknownKeys(json, const {'origin', 'path'}, field);
    final originText = _requiredString(json, 'origin', '$field.origin', 2048);
    final Uri origin;
    try {
      origin = Uri.parse(originText);
    } on FormatException catch (error) {
      throw PluginFormatException('$field.origin', error.message, originText);
    }
    if (origin.scheme != 'https' ||
        origin.host.isEmpty ||
        origin.userInfo.isNotEmpty ||
        origin.hasQuery ||
        origin.hasFragment ||
        (origin.path.isNotEmpty && origin.path != '/')) {
      throw PluginFormatException(
        '$field.origin',
        'must be an HTTPS origin without credentials, path, query, or fragment',
      );
    }
    final rawPath = json['path'];
    if (rawPath != null && rawPath is! String) {
      throw PluginFormatException('$field.path', 'must be a string or null');
    }
    final path = rawPath as String?;
    if (path != null &&
        (path.isEmpty ||
            path.length > 2048 ||
            !path.startsWith('/') ||
            path.contains('\\') ||
            path.contains('\u0000') ||
            path.contains('?') ||
            path.contains('#') ||
            path.split('/').any((part) => part == '.' || part == '..'))) {
      throw PluginFormatException(
        '$field.path',
        'must be an absolute URL path glob without traversal, query, or fragment',
      );
    }
    return PluginHttpPermission(origin: Uri.parse(origin.origin), path: path);
  }

  final Uri origin;
  final String? path;

  Map<String, Object?> toJson() => {
    'origin': origin.origin,
    if (path != null) 'path': path,
  };
}

class PluginManifest {
  PluginManifest({
    required this.id,
    required this.version,
    required this.name,
    required this.description,
    required this.entry,
    required List<PluginToolDeclaration> tools,
    required Map<String, Object?> configSchema,
    required Map<String, Object?> configDefaults,
    required List<PluginHttpPermission> httpPermissions,
    this.systemPrompt,
  }) : schemaVersion = 1,
       tools = List.unmodifiable(tools),
       configSchema = Map.unmodifiable(configSchema),
       configDefaults = Map.unmodifiable(configDefaults),
       httpPermissions = List.unmodifiable(httpPermissions);

  factory PluginManifest.parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw PluginFormatException('manifest', 'invalid JSON: ${error.message}');
    }
    if (decoded is! Map<String, Object?>) {
      throw const PluginFormatException('manifest', 'must be a JSON object');
    }
    return PluginManifest.fromJson(decoded);
  }

  factory PluginManifest.fromJson(Map<String, Object?> json) {
    _rejectUnknownKeys(json, const {
      'schemaVersion',
      'id',
      'version',
      'name',
      'description',
      'entry',
      'tools',
      'configSchema',
      'configDefaults',
      'httpPermissions',
      'systemPrompt',
    }, 'manifest');
    if (json['schemaVersion'] != 1) {
      throw const PluginFormatException(
        'schemaVersion',
        'must be the integer 1',
      );
    }
    final id = _requiredString(json, 'id', 'id', 253);
    if (!_pluginIdPattern.hasMatch(id) ||
        id.split('.').any((part) => part.length > 63 || part.endsWith('-'))) {
      throw const PluginFormatException(
        'id',
        'must be a lowercase reverse-DNS identifier',
      );
    }
    final version = _requiredString(json, 'version', 'version', 100);
    if (!_semverPattern.hasMatch(version)) {
      throw const PluginFormatException('version', 'must be valid SemVer');
    }
    final name = _requiredString(
      json,
      'name',
      'name',
      pluginManifestMaxNameLength,
    );
    final description = _requiredString(
      json,
      'description',
      'description',
      pluginManifestMaxDescriptionLength,
    );
    final entry = _requiredString(json, 'entry', 'entry', 1024);
    _validateRelativePosixPath(entry, 'entry');

    final rawTools = json['tools'] ?? const <Object?>[];
    if (rawTools is! List) {
      throw const PluginFormatException('tools', 'must be an array');
    }
    final tools = <PluginToolDeclaration>[];
    final toolNames = <String>{};
    for (var index = 0; index < rawTools.length; index++) {
      final field = 'tools[$index]';
      final rawTool = rawTools[index];
      if (rawTool is! Map<String, Object?>) {
        throw PluginFormatException(field, 'must be an object');
      }
      final tool = PluginToolDeclaration.fromJson(rawTool, field: field);
      if (!toolNames.add(tool.name)) {
        throw PluginFormatException('$field.name', 'must be unique');
      }
      tools.add(tool);
    }

    final configSchema = json['configSchema'] == null
        ? const <String, Object?>{'type': 'object'}
        : _requiredMap(json, 'configSchema', 'configSchema');
    _validateObjectSchema(configSchema, 'configSchema');
    final configDefaults = json['configDefaults'] == null
        ? const <String, Object?>{}
        : _requiredMap(json, 'configDefaults', 'configDefaults');
    _ensureJsonValue(configDefaults, 'configDefaults');
    try {
      final result = JsonSchema.create(configSchema).validate(configDefaults);
      if (!result.isValid) {
        throw PluginFormatException(
          'configDefaults',
          'does not match configSchema: ${result.errors.join('; ')}',
        );
      }
    } on PluginFormatException {
      rethrow;
    } on Object catch (error) {
      throw PluginFormatException(
        'configDefaults',
        'could not be validated: $error',
      );
    }

    final rawPermissions = json['httpPermissions'] ?? const <Object?>[];
    if (rawPermissions is! List) {
      throw const PluginFormatException('httpPermissions', 'must be an array');
    }
    final permissions = <PluginHttpPermission>[];
    for (var index = 0; index < rawPermissions.length; index++) {
      final field = 'httpPermissions[$index]';
      final rawPermission = rawPermissions[index];
      if (rawPermission is! Map<String, Object?>) {
        throw PluginFormatException(field, 'must be an object');
      }
      permissions.add(
        PluginHttpPermission.fromJson(rawPermission, field: field),
      );
    }

    final rawPrompt = json['systemPrompt'];
    if (rawPrompt != null && rawPrompt is! String) {
      throw const PluginFormatException(
        'systemPrompt',
        'must be a string or null',
      );
    }
    final systemPrompt = rawPrompt as String?;
    if (systemPrompt != null &&
        systemPrompt.length > pluginManifestMaxSystemPromptLength) {
      throw const PluginFormatException(
        'systemPrompt',
        'exceeds 20000 characters',
      );
    }
    return PluginManifest(
      id: id,
      version: version,
      name: name,
      description: description,
      entry: entry,
      tools: tools,
      configSchema: configSchema,
      configDefaults: configDefaults,
      httpPermissions: permissions,
      systemPrompt: systemPrompt,
    );
  }

  final int schemaVersion;
  final String id;
  final String version;
  final String name;
  final String description;
  final String entry;
  final List<PluginToolDeclaration> tools;
  final Map<String, Object?> configSchema;
  final Map<String, Object?> configDefaults;
  final List<PluginHttpPermission> httpPermissions;
  final String? systemPrompt;

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'version': version,
    'name': name,
    'description': description,
    'entry': entry,
    'tools': tools.map((tool) => tool.toJson()).toList(growable: false),
    'configSchema': configSchema,
    'configDefaults': configDefaults,
    'httpPermissions': httpPermissions
        .map((permission) => permission.toJson())
        .toList(growable: false),
    if (systemPrompt != null) 'systemPrompt': systemPrompt,
  };
}

String _requiredString(
  Map<String, Object?> json,
  String key,
  String field,
  int maxLength,
) {
  final value = json[key];
  if (value is! String) {
    throw PluginFormatException(field, 'must be a string');
  }
  if (value.trim().isEmpty) {
    throw PluginFormatException(field, 'must not be empty');
  }
  if (value.length > maxLength) {
    throw PluginFormatException(field, 'exceeds $maxLength characters');
  }
  return value;
}

Map<String, Object?> _requiredMap(
  Map<String, Object?> json,
  String key,
  String field,
) {
  final value = json[key];
  if (value is! Map<String, Object?>) {
    throw PluginFormatException(field, 'must be an object');
  }
  _ensureJsonValue(value, field);
  return value;
}

void _rejectUnknownKeys(
  Map<String, Object?> json,
  Set<String> allowed,
  String field,
) {
  final unknown = json.keys.where((key) => !allowed.contains(key)).toList()
    ..sort();
  if (unknown.isNotEmpty) {
    throw PluginFormatException(field, 'unknown field: ${unknown.first}');
  }
}

void _validateObjectSchema(Map<String, Object?> schema, String field) {
  _ensureJsonValue(schema, field);
  if (schema['type'] != 'object') {
    throw PluginFormatException(field, 'must declare type: object');
  }
  try {
    JsonSchema.create(schema);
  } on Object catch (error) {
    throw PluginFormatException(field, 'invalid JSON Schema: $error');
  }
}

void _ensureJsonValue(Object? value, String field) {
  if (value == null || value is String || value is bool || value is num) {
    if (value is num && !value.isFinite) {
      throw PluginFormatException(field, 'must contain only JSON numbers');
    }
    return;
  }
  if (value is List) {
    for (final item in value) {
      _ensureJsonValue(item, field);
    }
    return;
  }
  if (value is Map) {
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw PluginFormatException(field, 'object keys must be strings');
      }
      _ensureJsonValue(entry.value, field);
    }
    return;
  }
  throw PluginFormatException(field, 'must contain only JSON values');
}

void _validateRelativePosixPath(String path, String field) {
  final parts = path.split('/');
  if (path.startsWith('/') ||
      path.endsWith('/') ||
      path.contains('\\') ||
      path.contains('\u0000') ||
      parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
    throw PluginFormatException(
      field,
      'must be a safe relative POSIX file path',
    );
  }
}
