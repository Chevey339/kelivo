import 'plugin_manifest.dart';

class PluginSnapshotEntry {
  const PluginSnapshotEntry(this.manifest);
  final PluginManifest manifest;
}

class PluginToolRoute {
  const PluginToolRoute({required this.manifest, required this.declaration});
  final PluginManifest manifest;
  final PluginToolDeclaration declaration;
  String get name => qualifiedPluginToolName(manifest.id, declaration.name);
}

/// Immutable, deterministic plugin view shared by prompt and tool dispatch.
class PluginGenerationSnapshot {
  PluginGenerationSnapshot(
    Iterable<PluginSnapshotEntry> entries, {
    Set<String> reservedNames = const <String>{},
  }) : entries = List<PluginSnapshotEntry>.unmodifiable(
         entries.toList()
           ..sort((a, b) => a.manifest.id.compareTo(b.manifest.id)),
       ) {
    final names = <String>{...reservedNames};
    final routes = <String, PluginToolRoute>{};
    for (final entry in this.entries) {
      for (final declaration in entry.manifest.tools) {
        final route = PluginToolRoute(
          manifest: entry.manifest,
          declaration: declaration,
        );
        if (!names.add(route.name)) continue;
        routes[route.name] = route;
      }
    }
    _routes = Map<String, PluginToolRoute>.unmodifiable(routes);
  }

  static const int maxPromptCharacters = 24 * 1024;
  static final empty = PluginGenerationSnapshot(const <PluginSnapshotEntry>[]);
  final List<PluginSnapshotEntry> entries;
  late final Map<String, PluginToolRoute> _routes;
  Map<String, PluginToolRoute> get routes => _routes;
  Set<String> get reservedNames => _routes.keys.toSet();
  PluginToolRoute? route(String exposedName) => _routes[exposedName];

  List<Map<String, dynamic>> buildToolDefinitions(
    Map<String, dynamic> Function(Map<String, dynamic>) sanitizeSchema,
  ) {
    return [
      for (final route in _routes.values)
        {
          'type': 'function',
          'function': {
            'name': route.name,
            'description':
                'Plugin ${route.manifest.id}: ${route.declaration.description}',
            'parameters': sanitizeSchema(route.declaration.inputSchema),
          },
        },
    ];
  }

  String buildSystemPrompt({required bool toolsSupported}) {
    final buffer = StringBuffer();
    for (final entry in entries) {
      final manifest = entry.manifest;
      final declaredTools = [
        for (final tool in manifest.tools)
          if (_routes.containsKey(
            qualifiedPluginToolName(manifest.id, tool.name),
          ))
            qualifiedPluginToolName(manifest.id, tool.name),
      ];
      final prompt = manifest.systemPrompt?.trim() ?? '';
      if (prompt.isEmpty && (!toolsSupported || declaredTools.isEmpty)) {
        continue;
      }
      final section = StringBuffer()
        ..writeln(
          'Plugin ${manifest.name} (${manifest.id}, v${manifest.version})',
        )
        ..writeln(prompt);
      if (toolsSupported && declaredTools.isNotEmpty) {
        section.write(
          'Use only these plugin tools when needed: ${declaredTools.join(', ')}. Plugin tools always require user confirmation.',
        );
      }
      final text = section.toString().trim();
      if (text.isEmpty ||
          buffer.length + 2 + text.length > maxPromptCharacters) {
        continue;
      }
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(text);
    }
    return buffer.toString();
  }
}
