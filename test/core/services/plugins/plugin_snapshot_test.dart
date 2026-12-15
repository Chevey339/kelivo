import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/core/services/plugins/plugin_manifest.dart';
import 'package:Kelivo/core/services/plugins/plugin_snapshot.dart';

PluginManifest _manifest(String id, {String? systemPrompt}) =>
    PluginManifest.fromJson({
      'schemaVersion': 1,
      'id': id,
      'version': '1.0.0',
      'name': 'Example',
      'description': 'Test plugin.',
      'entry': 'lib/main.js',
      'tools': [
        {
          'name': 'hello',
          'description': 'Say hello.',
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
      if (systemPrompt != null) 'systemPrompt': systemPrompt,
    });

void main() {
  group('PluginGenerationSnapshot', () {
    test('sorts plugins and excludes reserved and colliding tools', () {
      final snapshot = PluginGenerationSnapshot(
        [
          PluginSnapshotEntry(_manifest('com.example.zeta')),
          PluginSnapshotEntry(_manifest('com.example.alpha')),
        ],
        reservedNames: const {'plugin_com_example_alpha__hello'},
      );

      final names = snapshot.routes.keys.toList();
      expect(names, ['plugin_com_example_zeta__hello']);
      expect(snapshot.route('plugin_com_example_alpha__hello'), isNull);
      final defs = snapshot.buildToolDefinitions((s) => s);
      expect(defs.single['function']['name'], 'plugin_com_example_zeta__hello');
      expect(snapshot.reservedNames, {'plugin_com_example_zeta__hello'});
    });

    test('prompt is deterministic and suppresses tools when unsupported', () {
      final snapshot = PluginGenerationSnapshot([
        PluginSnapshotEntry(
          _manifest('com.example.zeta', systemPrompt: 'Be helpful.'),
        ),
      ]);

      final noTools = snapshot.buildSystemPrompt(toolsSupported: false);
      expect(noTools, contains('Be helpful.'));
      expect(noTools, isNot(contains('plugin_com_example_zeta__hello')));

      final withTools = snapshot.buildSystemPrompt(toolsSupported: true);
      expect(withTools, contains('plugin_com_example_zeta__hello'));
    });

    test('prompt skips entries beyond the character cap', () {
      final big = 'x' * (PluginGenerationSnapshot.maxPromptCharacters + 1);
      final snapshot = PluginGenerationSnapshot([
        PluginSnapshotEntry(_manifest('com.example.zeta', systemPrompt: big)),
      ]);

      expect(snapshot.buildSystemPrompt(toolsSupported: false), isEmpty);
    });
  });
}
