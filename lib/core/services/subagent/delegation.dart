import '../../models/chat_message.dart';
import '../../models/message_part.dart';
import '../../models/assistant.dart';
import '../../models/conversation.dart';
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

typedef DelegatedTask = ({String agent, String title, String prompt});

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

  /// Names are the model-facing selectors. Disambiguate duplicate display names
  /// (including an assistant actually named "general") with their stable IDs.
  static Map<String, Assistant> roster(
    Assistant parent,
    Iterable<Assistant> assistants,
  ) {
    final eligible = assistants.where(
      (a) =>
          a.id != parent.id &&
          a.availableAsSubagent &&
          parent.delegateAssistantIds.contains(a.id),
    );
    final result = <String, Assistant>{};
    for (final a in eligible) {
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

  static Map<String, dynamic> definition(Iterable<String> agents) => {
    'type': 'function',
    'function': {
      'name': name,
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
                  'enum': [general, ...agents],
                },
                'title': {
                  'type': 'string',
                  'description':
                      'Short user-facing task title, ideally under 20 characters.',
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
    Map<String, Assistant> roster,
  ) {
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
              when (agent == general || roster.containsKey(agent)) &&
                  title.trim().isNotEmpty &&
                  prompt.trim().isNotEmpty) {
            return (agent: agent, title: title.trim(), prompt: prompt.trim());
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
