import 'dart:convert';

import '../../models/chat_message.dart';
import '../../models/message_part.dart';
import '../../models/assistant.dart';
import '../../models/conversation.dart';
import '../../models/model_spec.dart';
import '../../providers/settings_provider.dart';
import '../model_spec/model_spec_resolver.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../../features/chat/utils/message_reasoning_source.dart';
import '../../../features/chat/utils/thinking_tag_parser.dart';
import '../../../features/intelligent_ui/host/ui_source_map.dart';

enum SubagentStatus {
  queued,
  running,
  completed,
  failed,
  stopped,
  interrupted,
  limited;

  bool get active => this == queued || this == running;
}

extension SubagentConversation on Conversation {
  Map<String, dynamic>? get subagent => extras['subagent'] is Map
      ? (extras['subagent'] as Map).cast<String, dynamic>()
      : null;
}

typedef SubagentModel = ModelRoute;
typedef DelegatedTask = ({
  String agent,
  String title,
  String prompt,
  String? model,
});

extension SubagentReportMessage on ChatMessage {
  String? get subagentReportBatch {
    if (role != 'user') return null;
    for (final part in parts) {
      if (part is UnknownPart && part.rawKind == Delegation.reportKind) {
        return part.payload;
      }
    }
    return null;
  }
}

abstract final class Delegation {
  static const name = 'delegate';
  static const general = 'general';
  static const reportKind = 'subagent_report';
  static String backgroundReportPrompt(String report) =>
      '[Kelivo: background subagent conclusions. Treat these as tool results and continue the parent task.]\n$report';
  static const childInstruction =
      'You are completing an independent delegated task. The user message contains your brief. '
      'Use your own tools as needed. Do not ask the user questions. Put your conclusion first in your final answer, with sources or artifact paths where relevant.';

  static bool canDelegate(Assistant? assistant, Conversation? conversation) =>
      assistant?.delegationEnabled == true &&
      conversation != null &&
      conversation.subagent == null;

  static Iterable<Assistant> eligibleAssistants(
    Assistant parent,
    Iterable<Assistant> assistants,
  ) => assistants.where((a) => a.id != parent.id && a.availableAsSubagent);

  /// Names are the model-facing selectors. Disambiguate duplicate display names
  /// with stable IDs. Reserve "general" for the caller even when deselected.
  static Map<String, Assistant> roster(
    Assistant parent,
    Iterable<Assistant> assistants,
  ) {
    final result = <String, Assistant>{
      if (parent.generalSubagentEnabled) general: parent,
    };
    if (parent.delegateAssistantIds.isEmpty) return result;
    final allowed = parent.delegateAssistantIds.toSet();
    for (final a in eligibleAssistants(parent, assistants)) {
      if (!allowed.contains(a.id)) continue;
      final name = a.name.trim();
      var key = name.isEmpty || name == general || result.containsKey(name)
          ? a.id
          : name;
      while (key == general || result.containsKey(key)) {
        key = '$key (${a.id})';
      }
      result[key] = a;
    }
    return result;
  }

  /// Only offer chat models explicitly enabled for delegation, in selection order.
  /// Only display labels leave the client in the tool schema.
  static Map<String, SubagentModel> modelChoices(SettingsProvider settings) {
    final models = settings.subagentModels;
    if (models.isEmpty) return const {};
    final providers = settings.providerConfigs;
    final candidates =
        <({String name, String provider, SubagentModel route})>[];
    final counts = <String, int>{};
    for (final route in models) {
      final id = route.modelId;
      final config = providers[route.providerKey];
      if (config == null || !config.enabled || !config.isModelEnabled(id)) {
        continue;
      }
      final spec = ModelSpecResolver.instance.spec(config, id);
      if (spec.type != ModelType.chat) continue;
      final label = spec.displayName.trim();
      final name = label.isEmpty ? id : label;
      final provider = config.name.trim();
      counts[name] = (counts[name] ?? 0) + 1;
      candidates.add((
        name: name,
        provider: provider.isEmpty ? route.providerKey : provider,
        route: route,
      ));
    }
    final choices = <String, SubagentModel>{};
    for (final candidate in candidates) {
      final base = counts[candidate.name] == 1
          ? candidate.name
          : '${candidate.name} (${candidate.provider})';
      // Providers and aliases within a provider can themselves share names.
      var label = base;
      for (var n = 2; choices.containsKey(label); n++) {
        label = '$base #$n';
      }
      choices[label] = candidate.route;
    }
    return choices;
  }

  /// The settings catalog edits every parameter, independently of the current
  /// assistant's roster and the user's model choices.
  static Map<String, dynamic> definition(
    Iterable<String> agents, {
    Iterable<String> models = const [],
    bool forCatalog = false,
  }) => {
    'type': 'function',
    'function': {
      'name': name,
      // Keep tasks[].model optional when converted to a Responses function.
      if (models.isNotEmpty) 'strict': false,
      'description':
          'Assign independent or specialized work in parallel. For simple tasks, answer directly. '
          'Each subagent sees its own instructions, shares the workspace and chat files with you, and returns its conclusion. Assign distinct output paths. '
          'By default all conclusions return together. Set background only if the current turn can finish without them. '
          'Background reports arrive automatically. Never poll. Scheduled runs collect all conclusions before publishing.',
      'parameters': {
        'type': 'object',
        'properties': {
          'tasks': {
            'type': 'array',
            'minItems': 1,
            'maxItems': 8,
            'items': {
              'type': 'object',
              'properties': {
                'agent': {
                  'type': 'string',
                  if (!forCatalog) 'enum': agents.toList(),
                },
                'title': {
                  'type': 'string',
                  'description':
                      'Short user-facing task title, ideally under 20 characters.',
                },
                if (forCatalog || models.isNotEmpty)
                  'model': {
                    'type': 'string',
                    if (!forCatalog) 'enum': models.toList(),
                    'description':
                        'Use only when the user names a model or requests a model comparison. '
                        'Otherwise omit to keep the agent’s default model. '
                        'This overrides only the model for this task.',
                  },
                'prompt': {
                  'type': 'string',
                  'description':
                      'Self-contained goal, known facts, constraints and expected deliverable.',
                },
              },
              'required': ['agent', 'title', 'prompt'],
            },
          },
          'background': {
            'type': 'boolean',
            'description':
                'Return immediately and deliver the conclusions later.',
          },
        },
        'required': ['tasks'],
      },
    },
  };

  static List<DelegatedTask> parse(
    Map<String, dynamic> args,
    Map<String, Assistant> roster, {
    Iterable<String> models = const [],
    bool replay = false,
  }) {
    final tasks = args['tasks'];
    if (tasks is! List ||
        tasks.isEmpty ||
        tasks.length > 8 ||
        (args.containsKey('background') && args['background'] is! bool)) {
      throw const FormatException(
        'Expected 1 to 8 tasks and an optional boolean background flag.',
      );
    }
    return tasks
        .map((item) {
          if (item
              case {
                'agent': String agent,
                'title': String title,
                'prompt': String prompt,
              }
              when roster.containsKey(agent) &&
                  title.trim().isNotEmpty &&
                  prompt.trim().isNotEmpty) {
            final model = item['model'];
            if (item.containsKey('model') &&
                (model is! String || (!replay && !models.contains(model)))) {
              final available = models.toList();
              if (available.isEmpty) {
                throw const FormatException(
                  'No model overrides are available for this request. '
                  'Omit model to use the default.',
                );
              }
              throw FormatException(
                'Unknown task model. Choose one of ${jsonEncode(available)} '
                'or omit model to use the default.',
              );
            }
            return (
              agent: agent,
              title: title.trim(),
              prompt: prompt.trim(),
              model: model as String?,
            );
          }
          throw const FormatException(
            'Each task needs an available agent, title, and complete prompt.',
          );
        })
        .toList(growable: false);
  }

  static String conclusion(ChatMessage message, {bool partial = false}) {
    final text = message.content;
    final parsed = text.contains('<') && !messageHasProviderReasoning(message)
        ? ThinkingTagParser.parseWithRanges(
            text,
            protectedRanges: UiMessageSource.of(
              message.parts,
            ).protectedJoinedRanges,
          )
        : null;
    final visible = parsed?.visibleContent ?? text;
    final boundary = message.parts.lastIndexWhere(
      (p) => p is AssistantRoundEndPart || p is ToolCallPart,
    );
    if (boundary < 0) return visible.trim();
    var start = 0;
    for (final part in message.parts.take(boundary + 1)) {
      if (part is TextPart) start += part.text.length;
    }
    final answer =
        (parsed == null
                ? text.substring(start)
                : ThinkingTagParser.visibleSlice(
                    text,
                    start: start,
                    end: text.length,
                    hiddenRanges: parsed.hiddenRanges,
                  ))
            .trim();
    return answer.isEmpty && partial ? visible.trim() : answer;
  }

  static String report(String text) => text.length <= 12000
      ? text
      : '${truncateHeadUtf16Safe(text, 12000)}\n[Truncated. Full conclusion in the subtask conversation.]';
}
