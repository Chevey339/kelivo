import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_manifest.dart';

void main() {
  group('PluginManifest', () {
    test('parses and round-trips the complete version 1 contract', () {
      final manifest = PluginManifest.fromJson(_validManifest());

      expect(manifest.schemaVersion, 1);
      expect(manifest.id, 'com.example.hello-world');
      expect(manifest.version, '1.2.3-beta.1+build.7');
      expect(manifest.tools.single.name, 'search_web');
      expect(manifest.configDefaults, {'query': 'Kelivo', 'limit': 3});
      expect(
        manifest.httpPermissions.single.origin.origin,
        'https://example.com:8443',
      );
      expect(manifest.httpPermissions.single.path, '/api/**');
      expect(
        PluginManifest.fromJson(manifest.toJson()).toJson(),
        manifest.toJson(),
      );
    });

    test('defaults optional collections and object configuration', () {
      final json = _validManifest()
        ..remove('tools')
        ..remove('configSchema')
        ..remove('configDefaults')
        ..remove('httpPermissions')
        ..remove('systemPrompt');
      final manifest = PluginManifest.fromJson(json);
      expect(manifest.tools, isEmpty);
      expect(manifest.configSchema, {'type': 'object'});
      expect(manifest.configDefaults, isEmpty);
      expect(manifest.httpPermissions, isEmpty);
      expect(manifest.systemPrompt, isNull);
    });

    test('qualifies tool names without changing the tool namespace', () {
      expect(
        qualifiedPluginToolName('com.example.hello-world', 'search_web'),
        'plugin_com_example_hello_world__search_web',
      );
    });

    test('rejects malformed JSON and non-object roots', () {
      expect(() => PluginManifest.parse('{'), _hasField('manifest'));
      expect(() => PluginManifest.parse('[]'), _hasField('manifest'));
    });

    const cases = <String, void Function(Map<String, Object?>)>{
      'schemaVersion': _unsupportedSchemaVersion,
      'manifest': _unknownField,
      'id': _uppercaseId,
      'version': _leadingZeroVersion,
      'entry': _traversingEntry,
      'name': _blankName,
      'description': _longDescription,
      'tools[1].name': _duplicateTool,
      'tools[0].name': _invalidToolName,
      'tools[0].inputSchema': _nonObjectToolSchema,
      'configSchema': _nonObjectConfigSchema,
      'configDefaults': _invalidConfigDefault,
      'httpPermissions[0].origin': _credentialOrigin,
      'httpPermissions[0].path': _relativePermissionPath,
      'systemPrompt': _longSystemPrompt,
    };
    cases.forEach((field, mutate) {
      test('rejects invalid $field', () {
        final json = _validManifest();
        mutate(json);
        expect(() => PluginManifest.fromJson(json), _hasField(field));
      });
    });

    test('rejects non-HTTPS origins and origins with extra URL components', () {
      for (final origin in [
        'http://example.com',
        'https://example.com/api',
        'https://example.com?query=yes',
        'https://example.com#fragment',
      ]) {
        final json = _validManifest();
        (json['httpPermissions'] as List)[0] = {'origin': origin};
        expect(
          () => PluginManifest.fromJson(json),
          _hasField('httpPermissions[0].origin'),
          reason: origin,
        );
      }
    });

    test('rejects unknown tool and permission fields', () {
      final json = _validManifest();
      (json['tools'] as List)[0]['unexpected'] = true;
      expect(() => PluginManifest.fromJson(json), _hasField('tools[0]'));

      final permissionJson = _validManifest();
      (permissionJson['httpPermissions'] as List)[0]['unexpected'] = true;
      expect(
        () => PluginManifest.fromJson(permissionJson),
        _hasField('httpPermissions[0]'),
      );
    });
  });
}

Map<String, Object?> _validManifest() =>
    jsonDecode(
          jsonEncode({
            'schemaVersion': 1,
            'id': 'com.example.hello-world',
            'version': '1.2.3-beta.1+build.7',
            'name': 'Hello plugin',
            'description': 'A small plugin used by the contract tests.',
            'entry': 'lib/main.js',
            'tools': [
              {
                'name': 'search_web',
                'description': 'Searches a fixture index.',
                'inputSchema': {
                  'type': 'object',
                  'properties': {
                    'query': {'type': 'string'},
                  },
                  'required': ['query'],
                  'additionalProperties': false,
                },
              },
            ],
            'configSchema': {
              'type': 'object',
              'properties': {
                'query': {'type': 'string', 'minLength': 1},
                'limit': {'type': 'integer', 'minimum': 1, 'maximum': 10},
              },
              'additionalProperties': false,
            },
            'configDefaults': {'query': 'Kelivo', 'limit': 3},
            'httpPermissions': [
              {'origin': 'https://example.com:8443', 'path': '/api/**'},
            ],
            'systemPrompt': 'Use the supplied tool when it helps.',
          }),
        )
        as Map<String, Object?>;

Matcher _hasField(String field) => throwsA(
  isA<PluginFormatException>().having((error) => error.field, 'field', field),
);

void _unsupportedSchemaVersion(Map<String, Object?> json) =>
    json['schemaVersion'] = 2;
void _unknownField(Map<String, Object?> json) => json['unknown'] = true;
void _uppercaseId(Map<String, Object?> json) => json['id'] = 'Com.example';
void _leadingZeroVersion(Map<String, Object?> json) =>
    json['version'] = '01.2.3';
void _traversingEntry(Map<String, Object?> json) =>
    json['entry'] = '../main.js';
void _blankName(Map<String, Object?> json) => json['name'] = '   ';
void _longDescription(Map<String, Object?> json) =>
    json['description'] = 'x' * (pluginManifestMaxDescriptionLength + 1);
void _duplicateTool(Map<String, Object?> json) =>
    (json['tools'] as List).add((json['tools'] as List)[0]);
void _invalidToolName(Map<String, Object?> json) =>
    (json['tools'] as List)[0]['name'] = 'SearchWeb';
void _nonObjectToolSchema(Map<String, Object?> json) =>
    (json['tools'] as List)[0]['inputSchema'] = {'type': 'array'};
void _nonObjectConfigSchema(Map<String, Object?> json) =>
    json['configSchema'] = {'type': 'string'};
void _invalidConfigDefault(Map<String, Object?> json) =>
    json['configDefaults'] = {'query': '', 'limit': 99};
void _credentialOrigin(Map<String, Object?> json) =>
    (json['httpPermissions'] as List)[0]['origin'] =
        'https://user:password@example.com';
void _relativePermissionPath(Map<String, Object?> json) =>
    (json['httpPermissions'] as List)[0]['path'] = 'api/**';
void _longSystemPrompt(Map<String, Object?> json) =>
    json['systemPrompt'] = 'x' * (pluginManifestMaxSystemPromptLength + 1);
