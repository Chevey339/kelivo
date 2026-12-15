import 'dart:collection';

import '../../../utils/utf16_safe_cut.dart';
import '../../providers/settings_provider.dart';
import '../api/builtin_tools.dart';

/// A budget counts actual model dispatches, including retries. The final
/// request uses the tool results already in the provider's native history.
class SubagentBudget {
  SubagentBudget(this.limit);

  final int limit;
  int requests = 0;
  bool limited = false;
  bool hasToolActivity = false;
  int _results = 0;
  final _recent = Queue<String>();

  /// Collect bounded activity as results arrive. Never deserialize a large
  /// transcript. Only the tool name, workspace path and outcome can cross
  /// the provider boundary, never raw output, command text or reasoning.
  void recordResult(
    String name,
    Map<String, dynamic> arguments, {
    Map? metadata,
  }) {
    hasToolActivity = true;
    _results++;
    final path = switch (name) {
      'read_file' ||
      'write_file' ||
      'edit_file' ||
      'list_dir' ||
      'grep' ||
      'glob' ||
      'view_image' => arguments['path'],
      _ => null,
    };
    if (_recent.length == 12) _recent.removeFirst();
    final outcome = switch (metadata?['workspace']) {
      {'status': 'ok'} => 'ok',
      {'status': 'denied'} => 'denied',
      {'status': 'error'} => 'failed',
      {'status': 'cancelled' || 'timeout' || 'interrupted'} => 'unfinished',
      _ => null,
    };
    _recent.add(
      [
        truncateHeadUtf16Safe(name, 80),
        if (path is String) truncateHeadTailUtf16Safe(path, 160, marker: '…'),
        if (outcome != null) '($outcome)',
      ].join(' '),
    );
  }

  String? progressPreview;

  String progress(String visible) {
    progressPreview = truncateHeadUtf16Safe(visible, 220);
    final text = visible.length > 4000
        ? '…${visible.substring(utf16SafeTailStart(visible, visible.length - 4000))}'
        : visible;
    return [
      if (text.isNotEmpty) text,
      '[Kelivo: incomplete subtask. $requests model requests, $_results tool results. '
          'Activity is not proof of success.]',
      if (_recent.isNotEmpty) 'Recent tools: ${_recent.join(', ')}',
    ].join('\n');
  }

  void beforeRequest() {
    // OAuth refresh may resend an encoded request. Never allow a previous
    // tool-enabled body to occupy the reserved last slot.
    if (requests >= limit ||
        requests == limit - 1 && hasToolActivity && !limited) {
      limited = true;
      throw StateError('Subtask model request limit reached');
    }
    requests++;
  }

  Map<String, dynamic> prepare(
    Map<String, dynamic> body,
    ProviderConfig config,
  ) {
    final remaining = limit - requests;
    // A single-request task must still be able to execute its first tool.
    // A retry without a tool round has nothing to summarize either.
    if (remaining <= 0) {
      limited = true;
      throw StateError('Subtask model request limit reached');
    }
    if (requests == 0 || remaining > 4 || !hasToolActivity) return body;
    final closing = remaining == 1;
    if (!closing && remaining != 4 && requests != 1) return body;

    final toolsLeft = remaining - 1;
    final note = closing
        ? '[Kelivo: last request for this subtask. Tools are disabled. '
              'Return your best answer now, including concrete findings, sources or artifact paths, '
              'what is unverified, and what remains to do. Do not claim unfinished work is complete.]'
        : '[Kelivo: $toolsLeft more tool-enabled ${toolsLeft == 1 ? 'request' : 'requests'}, including this one, '
              'then a final text-only request. Finish the deliverable now, including any file writes. '
              'Avoid starting new investigations.]';
    final key = body.containsKey('contents')
        ? 'contents'
        : body.containsKey('input')
        ? 'input'
        : 'messages';
    final history = body[key];
    final request = {...body};
    if (history is List && history.isNotEmpty) {
      request[key] = [
        ...history,
        {
          'role': 'user',
          if (key == 'contents')
            'parts': [
              {'text': note},
            ]
          else
            'content': note,
        },
      ];
    } else if (key == 'input' && history is String) {
      request[key] = '$history\n\n$note';
    } else if (closing) {
      limited = true;
      throw StateError('Subtask has no history for its final request');
    }
    if (closing) {
      BuiltInToolsHelper.removeToolOverrides(request, config);
      limited = true;
    }
    return request;
  }
}
