import '../../services/memory/memory_prompts.dart';
import '../../services/memory/memory_tools.dart';
import '../../services/search/search_tool_service.dart';
import '../../services/search/web_fetch_tool_service.dart';
import '../../../features/home/services/local_tools_service.dart';
import '../subagent/delegation.dart';
import '../workspace/workspace_tools_service.dart';
import 'generate_image_tool.dart';
import 'view_image_tool.dart';

enum BuiltInToolGroup { search, images, delegation, memory, local, workspace }

class BuiltInToolCatalogEntry {
  const BuiltInToolCatalogEntry({
    required this.name,
    required this.defaultDefinition,
    required this.group,
  });

  final String name;
  final Map<String, dynamic> defaultDefinition;
  final BuiltInToolGroup group;

  String? get defaultDescription {
    final function = defaultDefinition['function'];
    if (function is! Map) return null;
    final desc = function['description'];
    return desc is String ? desc : null;
  }
}

/// Ungated catalog of built-in tool schemas for the settings editor.
///
/// MCP tools are excluded: their names are dynamic and overrides would go stale.
abstract final class BuiltInToolCatalog {
  BuiltInToolCatalog._();

  static List<BuiltInToolCatalogEntry> entries({
    required MemoryPromptLang lang,
    required bool legacyMemoryMode,
  }) {
    final out = <BuiltInToolCatalogEntry>[
      BuiltInToolCatalogEntry(
        name: SearchToolService.toolName,
        defaultDefinition: SearchToolService.getToolDefinition(),
        group: BuiltInToolGroup.search,
      ),
      BuiltInToolCatalogEntry(
        name: WebFetchToolService.toolName,
        defaultDefinition: WebFetchToolService.getToolDefinition(),
        group: BuiltInToolGroup.search,
      ),
      BuiltInToolCatalogEntry(
        name: ViewImageTool.name,
        defaultDefinition: ViewImageTool.withHistory(
          WorkspaceToolsService.definitions().singleWhere(
            (definition) => _toolName(definition) == ViewImageTool.name,
          ),
        ),
        group: BuiltInToolGroup.images,
      ),
      BuiltInToolCatalogEntry(
        name: GenerateImageTool.name,
        defaultDefinition: GenerateImageTool.definition(allowReferences: true),
        group: BuiltInToolGroup.images,
      ),
      BuiltInToolCatalogEntry(
        name: Delegation.name,
        defaultDefinition: Delegation.definition(const [], forCatalog: true),
        group: BuiltInToolGroup.delegation,
      ),
    ];

    final memoryDefs = legacyMemoryMode
        ? MemoryTools.legacyDefinitions(lang)
        : MemoryTools.catalogDefinitions(lang);
    for (final def in memoryDefs) {
      final name = _toolName(def);
      if (name == null) continue;
      out.add(
        BuiltInToolCatalogEntry(
          name: name,
          defaultDefinition: def,
          group: BuiltInToolGroup.memory,
        ),
      );
    }

    for (final name in LocalToolNames.all) {
      if (name == GenerateImageTool.name) continue;
      if (!LocalToolsService.isAvailableOnThisPlatform(name)) continue;
      out.add(
        BuiltInToolCatalogEntry(
          name: name,
          defaultDefinition: LocalToolsService.definitionFor(name),
          group: BuiltInToolGroup.local,
        ),
      );
    }
    out.add(
      BuiltInToolCatalogEntry(
        name: LocalToolNames.todoWrite,
        defaultDefinition: LocalToolsService.definitionFor(
          LocalToolNames.todoWrite,
        ),
        group: BuiltInToolGroup.local,
      ),
    );
    for (final definition in WorkspaceToolsService.definitions()) {
      if (_toolName(definition) == ViewImageTool.name) continue;
      out.add(
        BuiltInToolCatalogEntry(
          name: _toolName(definition)!,
          defaultDefinition: definition,
          group: BuiltInToolGroup.workspace,
        ),
      );
    }
    return out;
  }

  static String? _toolName(Map<String, dynamic> def) {
    final function = def['function'];
    if (function is! Map) return null;
    final name = function['name'];
    return name is String ? name : null;
  }
}
