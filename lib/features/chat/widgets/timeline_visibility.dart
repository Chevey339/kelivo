import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../core/models/chat_message.dart';
import '../../../core/services/chat/chat_service.dart';
import '../../../core/services/subagent/delegation.dart';
import '../../../shared/markdown/tool_result_images.dart';
import '../../../core/services/tools/view_image_tool.dart';
import '../../../utils/mcp_structured_image.dart';
import '../../home/services/ask_user_interaction_service.dart';
import '../../home/services/local_tools_service.dart';
import '../../home/services/tool_approval_service.dart';
import 'screen_time_tool_ui.dart';
import 'weather_tool_ui.dart';
import 'package:Kelivo/theme/app_font_weights.dart';

/// Built-in search is cited elsewhere and must not create a timeline card.
const String kBuiltinSearchToolName = 'builtin_search';

/// The request stays scoped to its conversation. A subtask also presents
/// its controls on the latest parent assignment, including background resumes.
typedef PendingApprovalKey = ({
  String conversationId,
  String toolCallId,
  ({String parent, String message, String call})? delegate,
});

List<PendingApprovalKey> timelineApprovalKeys(
  ToolApprovalService? approvals,
  ChatService? chat,
) {
  if (approvals == null || !approvals.hasPending) return const [];
  final keys = <PendingApprovalKey>[];
  for (final request in approvals.pendingRequests) {
    final id = request.conversationId ?? '';
    final child = chat?.getConversation(id);
    final assignment = child?.subagent == null ? null : child!.latestAssignment;
    keys.add((
      conversationId: id,
      toolCallId: request.toolCallId,
      delegate: switch (assignment) {
        {
          'parent': final String parent,
          'message': final String message,
          'call': final String call,
        } =>
          (parent: parent, message: message, call: call),
        _ => null,
      },
    ));
  }
  return keys;
}

int delegateApprovalCount(
  List<PendingApprovalKey> pending,
  ChatMessage message,
  String callId,
) {
  if (pending.isEmpty) return 0;
  final owner = (
    parent: message.conversationId,
    message: message.id,
    call: callId,
  );
  return pending.where((key) => key.delegate == owner).length;
}

/// Whether [toolName] is allowed to occupy a chain-of-thought step.
bool toolCreatesTimelineCard(String toolName) =>
    toolName != kBuiltinSearchToolName;

/// Visibility used by both the renderer and the list extent estimate.
///
/// - [showToolCards] shows every real tool card
/// - ask-user is always visible so generation is not blocked
/// - a loading tool stays visible when it has a pending approval
bool isTimelineToolVisible({
  required String toolName,
  required bool loading,
  required bool showToolCards,
  required bool pendingApproval,
  bool filterBuiltinSearch = true,
  bool todoDone = false,
}) {
  if (toolName == LocalToolNames.generateImage) return false;
  // 待办清单：进度在输入框上方的胶囊里，对话流只在清单全部完成时落一张
  // 「已完成清单」卡（todoDone），其余 todo_write 调用不画工具步骤。
  if (toolName == LocalToolNames.todoWrite) return todoDone;
  if (filterBuiltinSearch && !toolCreatesTimelineCard(toolName)) return false;
  if (showToolCards) return true;
  if (toolName == LocalToolNames.askUser || toolName == 'delegate') return true;
  return loading && pendingApproval;
}

/// Visible rows and the number of steps behind the expand row.
class CollapsedTimelineBlock<T> {
  const CollapsedTimelineBlock({
    required this.visibleSteps,
    required this.hiddenCount,
  });

  final List<T> visibleSteps;
  final int hiddenCount;

  bool get hasExpandRow => hiddenCount > 0;
}

/// Keep the last two rows and any earlier steps requiring attention, in order.
CollapsedTimelineBlock<T> collapseTimelineSteps<T>(
  List<T> steps, {
  required bool collapseThinkingSteps,
  bool Function(T step)? keepVisible,
}) {
  if (!collapseThinkingSteps || steps.length <= 2) {
    return CollapsedTimelineBlock<T>(visibleSteps: steps, hiddenCount: 0);
  }
  final tail = steps.length - 2;
  final visible = keepVisible == null
      ? steps.sublist(tail)
      : <T>[
          for (var i = 0; i < steps.length; i++)
            if (i >= tail || keepVisible(steps[i])) steps[i],
        ];
  return CollapsedTimelineBlock<T>(
    visibleSteps: visible,
    hiddenCount: steps.length - visible.length,
  );
}

/// Split tools into per-card blocks using cumulative [toolCounts] from content
/// splits. Each block collapses independently.
List<List<T>> splitToolsIntoTimelineBlocks<T>(
  List<T> tools, {
  List<int>? toolCounts,
}) {
  if (tools.isEmpty) return const [];
  if (toolCounts == null || toolCounts.isEmpty) {
    return <List<T>>[List<T>.of(tools)];
  }

  final blocks = <List<T>>[];
  var start = 0;
  for (final count in toolCounts) {
    final end = count.clamp(0, tools.length);
    if (end > start) {
      blocks.add(tools.sublist(start, end));
      start = end;
    }
  }
  if (start < tools.length) {
    blocks.add(tools.sublist(start));
  }
  return blocks.isEmpty ? <List<T>>[List<T>.of(tools)] : blocks;
}

/// Workspace tools that use the 44px timeline-step shell plus an inline body.
const Set<String> _workspaceToolNames = {
  'shell',
  'read_file',
  'write_file',
  'edit_file',
  'list_dir',
  'glob',
  'grep',
};

/// Workspace tools that only look at files. Adjacent ones fold into a single
/// "View files" row.
const Set<String> _workspaceLookToolNames = {
  'read_file',
  'list_dir',
  'glob',
  'grep',
};

/// Whether a workspace step may fold into a "View files" row. Steps that need
/// the user's eye stay on their own row: one waiting for approval, one that
/// failed or was denied, and a read that returned an image thumbnail.
bool isWorkspaceLookStep({
  required String toolName,
  required Map<String, dynamic>? metadata,
  required bool pendingApproval,
}) {
  if (!_workspaceLookToolNames.contains(toolName) || pendingApproval) {
    return false;
  }
  if (metadata == null) return true;
  if (metadata[kMcpResultMetadataKey] != null) return false;
  final status = _workspaceMetaString(metadata, 'status');
  return status.isEmpty || status == 'ok';
}

/// One command line under a workspace step title (12px / 17).
const double kEstimateWorkspaceSummaryLine = 17.0;

/// One stdout/stderr tail line (12px / 17).
const double kEstimateWorkspaceTailLine = 17.0;

/// Gap above the output box plus its vertical padding.
const double kEstimateWorkspaceOutputChrome = 18.0;

/// Environment-not-ready notice plus install button.
const double kEstimateWorkspaceEnvNotice = 42.0;

/// Gap plus the Deny / Allow row under a step waiting for approval.
const double kEstimateApprovalActions = 42.0;

/// One approval expands the entire group. Each child has a 48px row and
/// each pending call has its own actions, even when several belong to one child.
double estimateDelegateApprovalExtra(
  ChatService chat,
  ChatMessage message,
  String callId,
  int approvals,
) {
  final children = chat.subtasksFor(
    message.conversationId,
    messageId: message.id,
    callId: callId,
  );
  return children.length * 48 + approvals * kEstimateApprovalActions;
}

/// Extra height under a collapsed tool header. Not gated on the normal
/// four-line summary flag — ask-user, TTS, Screen Time, images, pending
/// approval, and workspace tool bodies each have their own structure.
double estimateToolExtraHeight({
  required String toolName,
  required Map<String, dynamic> arguments,
  required String? content,
  Map<String, dynamic>? metadata,
  required bool showToolResultSummary,
  required bool hideToolResultImages,
  required bool pendingApproval,
  bool loading = false,
  bool inputStreaming = false,
  required double textWidth,
  required double imageMaxWidth,
  required Map<String, double>? imageAspects,
  required double fontScale,
  required double Function(
    String text, {
    required double charsPerLine,
    required double? codeCharsPerLine,
    required double codeLineRatio,
    required int? collapsedCodeLines,
  })
  wrappedLineCount,
}) {
  if (toolName == LocalToolNames.askUser) {
    return _estimateAskUserExtra(
      arguments,
      content: content,
      textWidth: textWidth,
      fontScale: fontScale,
      wrappedLineCount: wrappedLineCount,
    );
  }

  final ttsText = toolName == LocalToolNames.textToSpeech
      ? (arguments['text'] ?? '').toString().trim()
      : '';
  if (ttsText.isNotEmpty) {
    return _estimateTtsReplayRowHeight * fontScale.clamp(0.85, 1.4);
  }

  final (cleanText, imagePaths) = parseToolResultImages(
    content,
    metadata: metadata,
  );
  if (toolName == LocalToolNames.screenTime) {
    final screenTime = ScreenTimeResult.tryParse(cleanText);
    if (screenTime != null &&
        (screenTime.isNoPermission || screenTime.hasApps)) {
      return _estimateScreenTimeExtra(screenTime, fontScale);
    }
  }
  if (toolName == LocalToolNames.weather) {
    final weather = WeatherToolResult.tryParse(cleanText);
    if (weather != null && !weather.isError) {
      return _estimateWeatherExtra(weather, fontScale);
    }
  }

  var extra = 0.0;
  final isWorkspace = _workspaceToolNames.contains(toolName);
  if (isWorkspace) {
    extra += pendingApproval
        ? _estimateWorkspaceApprovalExtra(
            toolName: toolName,
            arguments: arguments,
            textWidth: textWidth,
            fontScale: fontScale,
          )
        : _estimateWorkspaceToolCardExtra(
            toolName: toolName,
            arguments: arguments,
            content: content,
            metadata: metadata,
            loading: loading,
            inputStreaming: inputStreaming,
          );
  }
  final summaryFontSize = 12.0 * fontScale;
  final summaryLineHeight = summaryFontSize * 1.4;
  var hasSummary = false;

  if (pendingApproval && !isWorkspace) {
    extra += kEstimateApprovalActions;
    extra += _estimatePendingApprovalExtra(
      arguments,
      showToolResultSummary: showToolResultSummary,
      textWidth: textWidth,
      fontScale: fontScale,
      wrappedLineCount: wrappedLineCount,
    );
    hasSummary = showToolResultSummary;
  } else if (showToolResultSummary &&
      !isWorkspace &&
      !(toolName == ViewImageTool.name && imagePaths.isNotEmpty)) {
    final summary = cleanText.trim();
    if (summary.isNotEmpty) {
      final charWidth = summaryFontSize * 0.55;
      final charsPerLine = (textWidth / charWidth).clamp(8.0, 80.0);
      final lines = wrappedLineCount(
        summary,
        charsPerLine: charsPerLine,
        codeCharsPerLine: null,
        codeLineRatio: 1.0,
        collapsedCodeLines: null,
      ).clamp(0.0, 4.0);
      extra += lines * summaryLineHeight;
      hasSummary = lines > 0;
    }
  }

  if (!hideToolResultImages && imagePaths.isNotEmpty) {
    extra += usesCompactToolImage(toolName, imagePaths)
        ? timelineToolImageSize(
            imageMaxWidth,
            viewImageResultAspect(cleanText) ??
                imageAspects?[imagePaths.single],
          ).height
        : timelineToolImageHeight;
    if (hasSummary) extra += _estimateToolImageSummaryGap;
  }

  return extra;
}

/// Height the workspace step body adds beyond the 44px timeline-step shell.
///
/// Mirrors `WorkspaceStepBody`: a step that succeeded or was stopped is one
/// line; a command that failed or ran out of time keeps its command and a few
/// lines of output; a command that is running keeps a two-line output box.
double _estimateWorkspaceToolCardExtra({
  required String toolName,
  required Map<String, dynamic> arguments,
  required String? content,
  Map<String, dynamic>? metadata,
  required bool loading,
  required bool inputStreaming,
}) {
  final isShell = toolName == 'shell';
  final status = _workspaceMetaString(metadata, 'status');
  final hasCommand =
      isShell &&
      ((arguments['command'] ?? '').toString().trim().isNotEmpty ||
          _workspaceMetaString(metadata, 'command').isNotEmpty);
  final commandLine = hasCommand ? kEstimateWorkspaceSummaryLine : 0.0;
  // A command without a description keeps its command line in every state.
  final quiet =
      hasCommand && (arguments['description'] ?? '').toString().trim().isEmpty
      ? kEstimateWorkspaceSummaryLine
      : 0.0;
  double output(int lines) => lines == 0
      ? 0
      : kEstimateWorkspaceOutputChrome + lines * kEstimateWorkspaceTailLine;

  if (status.isEmpty) {
    if (!isShell || !loading) return 0;
    // While the command is being typed it is one line; once it runs, the
    // two-line output box sits under it.
    return hasCommand && !inputStreaming
        ? commandLine + output(2)
        : kEstimateWorkspaceSummaryLine;
  }
  if (status == 'denied') {
    return kEstimateWorkspaceSummaryLine + (quiet > 0 ? quiet + 6 : 0);
  }
  final timedOut =
      status == 'timeout' ||
      status == 'interrupted' ||
      _workspaceMetaFlag(metadata, 'timedOut') ||
      _workspaceMetaFlag(metadata, 'interrupted');
  if (timedOut) {
    return hasCommand
        ? commandLine +
              output(_workspaceEstimateTailLineCount(content, metadata, 2))
        : 0;
  }
  if (status == 'cancelled' || _workspaceMetaFlag(metadata, 'cancelled')) {
    return quiet;
  }
  final exitCode = int.tryParse(_workspaceMetaString(metadata, 'exitCode'));
  final failed = status == 'error' || (isShell && (exitCode ?? 0) != 0);
  if (!failed) return quiet;
  final tail = isShell
      ? _workspaceEstimateTailLineCount(content, metadata, 3)
      : 0;
  var extra =
      commandLine +
      (tail > 0 ? output(tail) : kEstimateWorkspaceSummaryLine) +
      (commandLine > 0 && tail == 0 ? 6 : 0);
  if (_workspaceEstimateEnvNotReady(metadata)) {
    extra += kEstimateWorkspaceEnvNotice;
  }
  return extra;
}

/// The command block and the Deny / Allow row of a step awaiting approval.
double _estimateWorkspaceApprovalExtra({
  required String toolName,
  required Map<String, dynamic> arguments,
  required double textWidth,
  required double fontScale,
}) {
  final text =
      (toolName == 'shell'
              ? arguments['command']
              : arguments['path'] ?? arguments['pattern'] ?? '')
          .toString()
          .trim();
  var extra = kEstimateApprovalActions;
  if (text.isEmpty) return extra;
  // Timeline inset, card padding and the block's own padding.
  final blockWidth = math.max(80.0, textWidth - 72);
  final charsPerLine = math.max(8.0, blockWidth / (12.0 * fontScale * 0.6));
  final lines = const LineSplitter().convert(text);
  final folded = lines.length > 8;
  final shown = folded
      ? [...lines.take(5), ...lines.skip(lines.length - 2)]
      : lines;
  var rows = 0;
  for (final line in shown) {
    rows += math.max(1, (line.length / charsPerLine).ceil());
  }
  extra += rows * 18.0 * fontScale + (folded ? 36 + 30 : 18);
  if (const {'list_dir', 'glob', 'grep'}.contains(toolName)) extra += 23;
  return extra;
}

bool _workspaceMetaFlag(Map<String, dynamic>? metadata, String key) {
  if (metadata == null) return false;
  final nested = metadata['workspace'];
  final map = nested is Map ? nested : metadata;
  return map[key] == true;
}

String _workspaceMetaString(Map<String, dynamic>? metadata, String key) {
  if (metadata == null) return '';
  final nested = metadata['workspace'];
  final map = nested is Map ? nested : metadata;
  return (map[key] ?? '').toString().trim();
}

int _workspaceEstimateTailLineCount(
  String? content,
  Map<String, dynamic>? metadata,
  int max,
) {
  final text = [
    _workspaceMetaString(metadata, 'stdoutPreview'),
    _workspaceMetaString(metadata, 'stderrPreview'),
  ].where((part) => part.isNotEmpty).join('\n');
  if (text.isEmpty) return 0;
  final lines = const LineSplitter()
      .convert(text)
      .where((line) => line.trim().isNotEmpty)
      .length;
  return math.min(lines, max);
}

bool _workspaceEstimateEnvNotReady(Map<String, dynamic>? metadata) {
  if (metadata == null) return false;
  final nested = metadata['workspace'];
  final map = nested is Map ? nested : metadata;
  return map['status'] == 'error' && map['code'] == 'environment_not_ready';
}

const double _estimateTtsReplayRowHeight = 36;
const double timelineToolImageHeight = 120;
const double timelineToolImageMaxWidth = 240;
const double assistantMessageHorizontalPadding = 20;
const double timelineCardHorizontalPadding = 8;
const double timelineStepContentInset = 32;
const String timelineToolImageAspectsStorageId = 'timeline-tool-image-aspects';

bool usesCompactToolImage(String toolName, List<String> paths) =>
    paths.length == 1 && toolName == ViewImageTool.name;

final _viewImageSizePattern = RegExp(r'^Image \((\d+) x (\d+)\)\.$');

/// The workspace reader already records the snapshot size in its result.
double? viewImageResultAspect(String cleanText) {
  final match = _viewImageSizePattern.firstMatch(cleanText);
  if (match == null) return null;
  final width = int.tryParse(match[1]!);
  final height = int.tryParse(match[2]!);
  if (width == null || height == null || width <= 0 || height <= 0) return null;
  return width / height;
}

Size timelineToolImageSize(double availableWidth, double? aspect) {
  final width = availableWidth.clamp(0.0, timelineToolImageMaxWidth);
  if (aspect == null) return Size(width, timelineToolImageHeight);
  return Size(
    math.min(width, timelineToolImageHeight * aspect),
    math.min(timelineToolImageHeight, width / aspect),
  );
}

const double _estimateToolImageSummaryGap = 8;
const double _estimateAskUserOptionHeight = 40;
const double _estimateAskUserOptionGap = 7;
const double _estimateAskUserOtherHeight = 40;
const double _estimateAskUserSubmitHeight = 38;
const double _estimateAskUserAnsweredGap = 3;
const double _estimateAskUserAnsweredPad = 4;

/// Matches [_AskUserOptionRow]: 13px / 1.25, unlimited lines, minHeight 40.
double _estimateAskUserOptionRowHeight(
  String label, {
  required double textWidth,
  required double fontScale,
}) {
  final fontSize = 13.0 * fontScale;
  final optionTextWidth = math.max(40.0, textWidth - 28 - 44);
  final textHeight = _askUserLayoutHeight(
    label,
    fontSize: fontSize,
    height: 1.25,
    maxWidth: optionTextWidth,
    fontWeight: AppFontWeights.medium,
  );
  return math.max(
    _estimateAskUserOptionHeight * fontScale,
    textHeight + 16 * fontScale,
  );
}

double _askUserLayoutHeight(
  String text, {
  required double fontSize,
  required double height,
  required double maxWidth,
  FontWeight? fontWeight,
}) {
  if (text.trim().isEmpty) return fontSize * height;
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: fontSize,
        height: height,
        fontWeight: fontWeight,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: math.max(1.0, maxWidth));
  try {
    return math.max(fontSize * height, painter.height);
  } finally {
    painter.dispose();
  }
}

double _estimateAskUserExtra(
  Map<String, dynamic> arguments, {
  required String? content,
  required double textWidth,
  required double fontScale,
  required double Function(
    String text, {
    required double charsPerLine,
    required double? codeCharsPerLine,
    required double codeLineRatio,
    required int? collapsedCodeLines,
  })
  wrappedLineCount,
}) {
  final questions = AskUserInteractionService.normalizeQuestions(arguments);
  if (questions.isEmpty) return 20 * fontScale;
  final answeredContent = content;
  if (answeredContent != null && answeredContent.trim().isNotEmpty) {
    return _estimateAskUserAnsweredExtra(
      questions,
      answeredContent,
      textWidth: textWidth,
      fontScale: fontScale,
    );
  }
  final fontSize = 13.0 * fontScale;
  // Card padding (16+12) plus the Skip pill on the question row.
  final questionWidth = math.max(80.0, textWidth - 40 - 28 - 56);
  var extra = 0.0;
  for (final question in questions) {
    extra += _askUserLayoutHeight(
      question.question,
      fontSize: fontSize,
      height: 1.35,
      maxWidth: questionWidth,
    );
    extra += 8;
    for (final option in question.options) {
      extra += _estimateAskUserOptionRowHeight(
        option,
        textWidth: textWidth,
        fontScale: fontScale,
      );
      extra += _estimateAskUserOptionGap * fontScale;
    }
    extra += _estimateAskUserOtherHeight * fontScale;
    extra += 12;
  }
  extra += _estimateAskUserSubmitHeight * fontScale;
  return extra;
}

double _estimateAskUserAnsweredExtra(
  List<AskUserQuestion> questions,
  String content, {
  required double textWidth,
  required double fontScale,
}) {
  final questionFontSize = 12.5 * fontScale;
  final answerFontSize = 13.0 * fontScale;
  // Card padding (16+12) plus leftover message inset not in [textWidth].
  final innerWidth = math.max(80.0, textWidth - 40);
  final answers = _askUserAnsweredValues(content);
  var extra = 8.0;
  for (var i = 0; i < questions.length; i++) {
    final question = questions[i];
    extra += _askUserLayoutHeight(
      question.question,
      fontSize: questionFontSize,
      height: 1.35,
      maxWidth: innerWidth,
      fontWeight: AppFontWeights.semibold,
    );
    extra += _estimateAskUserAnsweredGap;
    extra += _askUserLayoutHeight(
      _askUserAnswerSummary(question.id, answers),
      fontSize: answerFontSize,
      height: 1.35,
      maxWidth: innerWidth,
      fontWeight: AppFontWeights.semibold,
    );
    extra += _estimateAskUserAnsweredPad;
    if (i != questions.length - 1) extra += 10;
  }
  return extra;
}

Map<dynamic, dynamic> _askUserAnsweredValues(String content) {
  try {
    final payload = jsonDecode(content);
    if (payload is Map) {
      final answers = payload['answers'];
      if (answers is Map) return answers;
    }
  } catch (_) {}
  return const <dynamic, dynamic>{};
}

String _askUserAnswerSummary(String questionId, Map<dynamic, dynamic> answers) {
  final raw = answers[questionId];
  if (raw is! Map) return ' ';
  if (raw['skipped'] == true) return 'Skipped';
  final value = raw['value'];
  if (value is List) {
    final joined = value.map((item) => item.toString()).join(', ');
    return joined.isEmpty ? ' ' : joined;
  }
  final text = value?.toString() ?? '';
  return text.isEmpty ? ' ' : text;
}

double _estimateScreenTimeExtra(ScreenTimeResult result, double fontScale) {
  final line = 16.0 * fontScale;
  if (result.isNoPermission) return line;
  final apps = result.apps.length.clamp(0, 3);
  return line + apps * (line + 2);
}

double _estimateWeatherExtra(WeatherToolResult result, double fontScale) {
  if (!result.hasCurrent) return 0;
  final line = 16.0 * fontScale;
  return line * 2;
}

double _estimatePendingApprovalExtra(
  Map<String, dynamic> arguments, {
  required bool showToolResultSummary,
  required double textWidth,
  required double fontScale,
  required double Function(
    String text, {
    required double charsPerLine,
    required double? codeCharsPerLine,
    required double codeLineRatio,
    required int? collapsedCodeLines,
  })
  wrappedLineCount,
}) {
  // Approve/deny sit in the header row — they add no extra vertical height.
  if (!showToolResultSummary) return 0;
  final entries = arguments.entries.take(2).map((e) {
    final v = e.value?.toString() ?? '';
    final truncated = v.length > 40 ? '${v.substring(0, 40)}...' : v;
    return '${e.key}: $truncated';
  });
  final summary = entries.join(', ');
  if (summary.isEmpty) return 0;
  final fontSize = 12.0 * fontScale;
  final charWidth = fontSize * 0.55;
  final charsPerLine = (textWidth / charWidth).clamp(8.0, 80.0);
  final lines = wrappedLineCount(
    summary,
    charsPerLine: charsPerLine,
    codeCharsPerLine: null,
    codeLineRatio: 1.0,
    collapsedCodeLines: null,
  ).clamp(0.0, 2.0);
  return lines * (fontSize * 1.4);
}
