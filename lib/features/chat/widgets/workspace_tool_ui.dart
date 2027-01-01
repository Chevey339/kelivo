import 'tool_permission_widgets.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/tool_permission_mode.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/workspace/shell_output_buffer.dart';
import 'package:Kelivo/core/services/workspace/tool_run_registry.dart';
import 'package:Kelivo/core/services/workspace/workspace_runtime.dart';
import 'package:Kelivo/core/services/workspace/workspace_tools_service.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/features/workspace/workspace_file_navigation.dart';
import 'package:Kelivo/features/workspace/workspace_layout.dart';
import 'package:Kelivo/features/workspace/workspace_navigation.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/action_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/ios_tile_button.dart';
import 'package:Kelivo/theme/app_font_weights.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/utils/mcp_structured_image.dart';

import 'chat_surface.dart';

export 'package:Kelivo/features/workspace/workspace_file_navigation.dart';

/// Snapshot of a tool call used by workspace cards and the detail sheet.
class WorkspaceToolPart {
  const WorkspaceToolPart({
    required this.id,
    required this.toolName,
    this.arguments = const <String, dynamic>{},
    this.content,
    this.metadata,
    this.loading = false,
    this.inputStreaming = false,
  });

  final String id;
  final String toolName;
  final Map<String, dynamic> arguments;
  final String? content;
  final Map<String, dynamic>? metadata;
  final bool loading;

  /// The model is still writing this call's arguments.
  final bool inputStreaming;
}

bool isWorkspaceToolName(String name) =>
    WorkspaceToolsService.toolNames.contains(name);

/// True when this part should use workspace tool chrome. Routed by tool
/// name in every state (pending, running, done, error, and after reload)
/// so a missing `metadata['workspace']` wrapper cannot fall back to
/// "调用工具: …".
bool shouldUseWorkspaceToolUi(WorkspaceToolPart part) =>
    isWorkspaceToolName(part.toolName);

WorkspaceToolMetadata? workspaceMetadataFrom(Map<String, dynamic>? metadata) {
  if (metadata == null || metadata.isEmpty) return null;
  return WorkspaceToolMetadata.fromJson(metadata);
}

const Set<String> kWorkspaceImageExtensions = {
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.webp',
};

const Set<String> _kCodeExtensions = {
  '.dart',
  '.js',
  '.ts',
  '.tsx',
  '.jsx',
  '.py',
  '.rs',
  '.go',
  '.java',
  '.kt',
  '.c',
  '.h',
  '.cpp',
  '.cc',
  '.cs',
  '.swift',
  '.rb',
  '.php',
  '.json',
  '.yaml',
  '.yml',
  '.xml',
  '.html',
  '.css',
  '.sh',
  '.sql',
  '.toml',
};

const Set<String> _kTextExtensions = {
  '.md',
  '.txt',
  '.rst',
  '.rtf',
  '.log',
  '.markdown',
};

const Set<String> _kSpreadsheetExtensions = {'.csv', '.tsv', '.xls', '.xlsx'};

bool isWorkspaceImagePath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) return false;
  final noQuery = trimmed.split('?').first;
  return kWorkspaceImageExtensions.contains(p.extension(noQuery).toLowerCase());
}

IconData workspaceFileTypeIcon(String path) {
  final ext = p.extension(path.split('?').first).toLowerCase();
  if (kWorkspaceImageExtensions.contains(ext) ||
      ext == '.svg' ||
      ext == '.bmp' ||
      ext == '.heic') {
    return Lucide.FileImage;
  }
  if (_kCodeExtensions.contains(ext)) return Lucide.FileCode;
  if (_kTextExtensions.contains(ext)) return Lucide.FileText;
  if (_kSpreadsheetExtensions.contains(ext)) return Lucide.FileSpreadsheet;
  return Lucide.File;
}

bool workspaceReadWasImage({
  required WorkspaceToolPart part,
  WorkspaceToolMetadata? meta,
}) {
  final raw = part.metadata;
  if (raw != null && raw[kMcpResultMetadataKey] != null) return true;
  final content = part.content ?? '';
  if (content.contains('![](') || content.contains('![')) return true;
  final path = meta?.path ?? (part.arguments['path'] ?? '').toString();
  return isWorkspaceImagePath(path);
}

/// The tool's own name, for settings and for steps whose target is unknown.
String workspaceToolTitle(AppLocalizations l10n, String toolName) {
  return switch (toolName) {
    'shell' => l10n.workspaceToolTitleShell,
    'read_file' => l10n.workspaceToolTitleReadFile,
    'view_image' => l10n.workspaceToolTitleViewImage,
    'write_file' => l10n.workspaceToolTitleWriteFile,
    'edit_file' => l10n.workspaceToolTitleEditFile,
    'list_dir' => l10n.workspaceToolTitleListDir,
    'glob' => l10n.workspaceToolTitleGlob,
    'grep' => l10n.workspaceToolTitleGrep,
    _ => toolName,
  };
}

final _whitespaceRun = RegExp(r'\s+');

String _singleLine(String text) => text.trim().replaceAll(_whitespaceRun, ' ');

/// The last segment of a file path or image URL.
String workspaceTargetName(String target, {bool fileNameOnly = false}) {
  final trimmed = target.trim();
  if (trimmed.isEmpty) return '';
  final uri = Uri.tryParse(trimmed);
  if (uri != null &&
      uri.hasAuthority &&
      (uri.isScheme('http') || uri.isScheme('https'))) {
    final fallback = fileNameOnly ? '' : uri.host;
    try {
      final last = uri.pathSegments.where((part) => part.isNotEmpty).lastOrNull;
      if (last == null) return fallback;
      if (!fileNameOnly) return last;
      // A proxy may embed another URL. Only that URL has its own query and
      // fragment; a literal '#' in an ordinary filename belongs to the name.
      final path = last.contains('://') || last.startsWith('//')
          ? Uri.tryParse(last)?.pathSegments.lastOrNull
          : last;
      return path == null ? '' : p.windows.basename(path);
    } on FormatException {
      return fallback;
    }
  }
  // Stored tool paths may come from a different operating system.
  final style =
      p.windows.isAbsolute(trimmed) && !p.windows.isRootRelative(trimmed)
      ? p.windows
      : p.posix;
  final name = style.basename(trimmed);
  return name.isEmpty ? trimmed : name;
}

/// What a step is doing, in plain words. A shell step uses the sentence the
/// model wrote for it; the other tools are described from their arguments.
/// Falls back to the tool's name while the arguments are unknown.
String workspaceStepTitle(
  AppLocalizations l10n,
  String toolName,
  Map<String, dynamic> arguments,
) {
  String argument(String key) => (arguments[key] ?? '').toString();
  final name = workspaceTargetName(argument('path'));
  final pattern = _singleLine(argument('pattern'));
  switch (toolName) {
    case 'shell':
      final description = _singleLine(argument('description'));
      if (description.isNotEmpty) return description;
    case 'read_file':
      if (name.isNotEmpty) return l10n.workspaceToolStepRead(name);
    case 'view_image':
      if (name.isNotEmpty) return l10n.workspaceToolStepView(name);
    case 'write_file':
      if (name.isNotEmpty) return l10n.workspaceToolStepWrite(name);
    case 'edit_file':
      if (name.isNotEmpty) return l10n.workspaceToolStepEdit(name);
    case 'list_dir':
      final path = _singleLine(argument('path'));
      if (path.isNotEmpty) return l10n.workspaceToolStepList(path);
    case 'glob':
      if (pattern.isNotEmpty) return l10n.workspaceToolStepGlob(pattern);
    case 'grep':
      if (pattern.isNotEmpty) return l10n.workspaceToolStepGrep(pattern);
  }
  return workspaceToolTitle(l10n, toolName);
}

IconData workspaceToolIcon(String toolName) {
  return switch (toolName) {
    'shell' => Lucide.Terminal,
    'read_file' => Lucide.FileText,
    'view_image' => Lucide.Image,
    'write_file' => Lucide.FilePlus,
    'edit_file' => Lucide.FilePen,
    'list_dir' => Lucide.FolderOpen,
    'glob' => Lucide.FileSearch,
    'grep' => Lucide.TextSearch,
    _ => Lucide.Wrench,
  };
}

String workspaceCommandOf(
  WorkspaceToolPart part, {
  WorkspaceToolMetadata? meta,
  ToolRun? run,
}) {
  final fromMeta = meta?.command?.trim() ?? '';
  if (fromMeta.isNotEmpty) return fromMeta;
  final fromRun = run?.command?.trim() ?? '';
  if (fromRun.isNotEmpty) return fromRun;
  return (part.arguments['command'] ?? '').toString();
}

String workspacePathOf(WorkspaceToolPart part, {WorkspaceToolMetadata? meta}) {
  final fromMeta = meta?.path?.trim() ?? '';
  if (fromMeta.isNotEmpty) return fromMeta;
  final args = part.arguments;
  final path = (args['path'] ?? '').toString().trim();
  if (path.isNotEmpty) return path;
  return (args['pattern'] ?? '').toString();
}

String workspacePatternOf(WorkspaceToolPart part) {
  return (part.arguments['pattern'] ?? '').toString();
}

int? workspaceWriteLineCount(WorkspaceToolPart part) {
  if (!part.arguments.containsKey('content')) return null;
  final content = part.arguments['content']?.toString() ?? '';
  if (content.isEmpty) return 0;
  return const LineSplitter().convert(content).length;
}

String formatWorkspaceDuration(AppLocalizations l10n, int? durationMs) {
  if (durationMs == null) return '';
  if (durationMs < 1000) {
    return l10n.workspaceToolDurationMs(durationMs);
  }
  if (durationMs < 60000) {
    final sec = durationMs / 1000;
    return l10n.workspaceToolDurationSec(
      sec >= 10 || sec == sec.roundToDouble()
          ? sec.round().toString()
          : sec.toStringAsFixed(1),
    );
  }
  final total = (durationMs / 1000).round();
  final minutes = total ~/ 60;
  final seconds = total % 60;
  return seconds == 0
      ? l10n.workspaceToolDurationMin(minutes)
      : l10n.workspaceToolDurationMinSec(minutes, seconds);
}

/// Elapsed time of a step that is still running, as `m:ss`.
String formatWorkspaceElapsed(Duration elapsed) {
  final seconds = elapsed.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

int? workspaceDurationMs(WorkspaceToolMetadata? meta, ToolRun? run) {
  if (meta?.durationMs != null) return meta!.durationMs;
  if (run != null && run.status != ToolRunStatus.running) {
    return DateTime.now().difference(run.startedAt).inMilliseconds;
  }
  return null;
}

String? workspaceErrorMessage(
  WorkspaceToolPart part,
  WorkspaceToolMetadata? meta, {
  AppLocalizations? l10n,
}) {
  if (l10n != null) {
    final translated = switch (meta?.code) {
      'path_outside' => l10n.wsDeniedPathOutside,
      'mount_readonly' => l10n.wsDeniedMountReadonly,
      'skills_readonly' => l10n.wsDeniedSkillsReadonly,
      'path_changed' => l10n.wsPathChanged,
      'context_changed' => l10n.wsContextChanged,
      _ => null,
    };
    if (translated != null) return translated;
  }
  final content = part.content?.trim() ?? '';
  if (content.isNotEmpty) {
    try {
      final decoded = jsonDecode(content);
      if (decoded is Map) {
        final message = decoded['message']?.toString().trim() ?? '';
        if (message.isNotEmpty) return message;
      }
    } catch (_) {}
  }
  if (meta?.status == 'error') {
    final code = meta?.code?.trim() ?? '';
    if (code.isNotEmpty) return code;
    if (content.isNotEmpty) return content;
  }
  return null;
}

List<String> workspaceOutputTailLines({
  required WorkspaceToolPart part,
  WorkspaceToolMetadata? meta,
  ToolRun? run,
}) {
  if (run != null) {
    return run.tailLines;
  }
  final preview = part.toolName == 'shell'
      ? [
          workspaceShellOutput(meta: meta),
          workspaceShellOutput(meta: meta, stderr: true),
        ].where((text) => text.isNotEmpty).join('\n')
      : meta?.stdoutPreview ?? '';
  if (preview.isNotEmpty) return const LineSplitter().convert(preview);
  return const <String>[];
}

String workspaceShellOutput({
  WorkspaceToolMetadata? meta,
  ToolRun? run,
  bool stderr = false,
}) {
  if (run != null) return stderr ? run.stderrSoFar : run.stdoutSoFar;
  return ShellOutputBuffer.normalize(
    (stderr ? meta?.stderrPreview : meta?.stdoutPreview) ?? '',
  );
}

Color _workspaceQuietFill(BuildContext context) => chatQuietFill(context);

String workspaceCodeFontFamily(BuildContext context) {
  try {
    final fam = context.watch<SettingsProvider>().codeFontFamily;
    if (fam == null || fam.isEmpty) return 'monospace';
    return fam;
  } on ProviderNotFoundException {
    return 'monospace';
  }
}

T? maybeRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } on ProviderNotFoundException {
    return null;
  }
}

void showToolApprovalDenyDialog(
  BuildContext context,
  ToolApprovalService approvalService,
  String toolCallId, {
  String? conversationId,
}) {
  final l10n = AppLocalizations.of(context)!;
  unawaited(
    showAppDialog<void>(
      context,
      child: _ToolApprovalDenyDialog(
        title: l10n.toolApprovalDenyTitle,
        hint: l10n.toolApprovalDenyHint,
        cancelLabel: l10n.workspaceToolCancel,
        denyLabel: l10n.workspaceToolDeny,
        onDeny: (reason) {
          approvalService.deny(
            toolCallId,
            reason: reason,
            conversationId: conversationId,
          );
        },
      ),
    ),
  );
}

class _ToolApprovalDenyDialog extends StatefulWidget {
  const _ToolApprovalDenyDialog({
    required this.title,
    required this.hint,
    required this.cancelLabel,
    required this.denyLabel,
    required this.onDeny,
  });

  final String title;
  final String hint;
  final String cancelLabel;
  final String denyLabel;
  final ValueChanged<String?> onDeny;

  @override
  State<_ToolApprovalDenyDialog> createState() =>
      _ToolApprovalDenyDialogState();
}

class _ToolApprovalDenyDialogState extends State<_ToolApprovalDenyDialog> {
  late final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _controller.text.trim();
    widget.onDeny(reason.isEmpty ? null : reason);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + bottomInset),
      child: SingleChildScrollView(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: AppFontWeights.emphasis,
              ),
            ),
            const SizedBox(height: 12),
            IosFormTextField(
              label: widget.hint,
              hintText: widget.hint,
              controller: _controller,
              autofocus: true,
              inlineLabel: false,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: IosTileButton(
                    icon: Lucide.X,
                    label: widget.cancelLabel,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: IosTileButton(
                    icon: Lucide.Check,
                    label: widget.denyLabel,
                    onTap: _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class WorkspaceFileChip extends StatelessWidget {
  const WorkspaceFileChip({
    super.key,
    required this.path,
    this.link,
    this.conversationId,
    this.displayName,
    this.parentPath,
    this.previewTitle,
    this.isDirectory = false,
    this.loading = false,
    this.tags = const <Widget>[],
    this.onTap,
  });

  static const ValueKey<String> chipKey = ValueKey<String>(
    'workspace-tool-file-chip',
  );

  final String path;
  final String? link;
  final String? conversationId;
  final String? displayName;
  final String? parentPath;
  final String? previewTitle;
  final bool isDirectory;
  final bool loading;
  final List<Widget> tags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = chatSurfaceForegroundPalette(context);
    final name =
        displayName ?? (p.basename(path).isEmpty ? path : p.basename(path));
    final parent = parentPath;
    final labelStyle = TextStyle(
      fontSize: 12,
      fontFamily: workspaceCodeFontFamily(context),
      color: fg.body,
    );
    final nameLabel = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: labelStyle,
    );
    final open =
        onTap ??
        ((link == null || link!.isEmpty)
            ? null
            : () {
                unawaited(
                  openWorkspaceLinkedFile(
                    context,
                    link,
                    conversationId: conversationId,
                    title: previewTitle ?? name,
                  ),
                );
              });
    return Tooltip(
      message: path,
      child: IosCardPress(
        key: chipKey,
        borderRadius: BorderRadius.circular(8),
        baseColor: _workspaceQuietFill(context),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        onTap: open,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isDirectory ? Lucide.Folder : workspaceFileTypeIcon(path),
              size: 14,
              color: fg.muted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: parent == null
                  ? nameLabel
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        nameLabel,
                        Text(
                          parent,
                          style: labelStyle.copyWith(
                            fontSize: 11,
                            color: fg.muted,
                          ),
                        ),
                      ],
                    ),
            ),
            if (open == null) ...[
              const SizedBox(width: 6),
              Text(
                loading
                    ? AppLocalizations.of(context)!.workspaceToolRunning
                    : AppLocalizations.of(
                        context,
                      )!.workspaceFilePreviewUnavailable,
                style: TextStyle(fontSize: 11, color: fg.muted),
              ),
            ],
            for (final tag in tags) ...[const SizedBox(width: 6), tag],
          ],
        ),
      ),
    );
  }
}

/// Keys for workspace tool status text. The former capsule widget was removed.
abstract final class WorkspaceStatusBadge {
  static const ValueKey<String> exitErrorKey = ValueKey<String>(
    'workspace-tool-badge-exit-error',
  );
  static const ValueKey<String> timeoutKey = ValueKey<String>(
    'workspace-tool-badge-timeout',
  );
  static const ValueKey<String> cancelledKey = ValueKey<String>(
    'workspace-tool-badge-cancelled',
  );
  static const ValueKey<String> interruptedKey = ValueKey<String>(
    'workspace-tool-badge-interrupted',
  );
  static const ValueKey<String> deniedKey = ValueKey<String>(
    'workspace-tool-badge-denied',
  );
  static const ValueKey<String> runningKey = ValueKey<String>(
    'workspace-tool-badge-running',
  );
  static const ValueKey<String> approvalKey = ValueKey<String>(
    'workspace-tool-badge-approval',
  );
  static const ValueKey<String> completedKey = ValueKey<String>(
    'workspace-tool-badge-completed',
  );
  static const ValueKey<String> elapsedKey = ValueKey<String>(
    'workspace-tool-elapsed',
  );
  static const ValueKey<String> stopKey = ValueKey<String>(
    'workspace-tool-stop',
  );
}

class WorkspaceAddedRemovedCounts extends StatelessWidget {
  const WorkspaceAddedRemovedCounts({
    super.key,
    required this.added,
    required this.removed,
  });

  final int added;
  final int removed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          key: const ValueKey<String>('workspace-tool-added'),
          '+$added',
          style: TextStyle(
            fontSize: 12,
            fontWeight: AppFontWeights.semibold,
            color: colors.success,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          key: const ValueKey<String>('workspace-tool-removed'),
          '−$removed',
          style: TextStyle(
            fontSize: 12,
            fontWeight: AppFontWeights.semibold,
            color: cs.error,
          ),
        ),
      ],
    );
  }
}

/// Where a workspace step is in its life. Decides its icon, colour, the text
/// on its right and whether anything is shown under its title.
enum WorkspaceStepPhase {
  /// The model is still writing the call's arguments.
  preparing,
  awaitingApproval,
  running,
  done,
  failed,
  timedOut,
  stopped,
  interrupted,
  denied,
}

final _stepMetadata = Expando<(WorkspaceToolMetadata?,)>('workspace step meta');

/// A tool's own result, which it always wraps under `workspace`. Metadata a
/// provider attaches to a call that has not run yet is not a result.
WorkspaceToolMetadata? _resultMetadata(Map<String, dynamic>? metadata) =>
    metadata?['workspace'] is Map ? workspaceMetadataFrom(metadata) : null;

/// One workspace tool call as the timeline sees it right now: the persisted
/// result, the live process (if any) and a pending approval (if any).
class WorkspaceStepView {
  WorkspaceStepView({
    required this.part,
    required this.conversationId,
    this.run,
    this.pending,
  }) : meta = (_stepMetadata[part] ??= (_resultMetadata(part.metadata),)).$1 {
    phase = _resolvePhase();
  }

  final WorkspaceToolPart part;
  final String conversationId;
  final WorkspaceToolMetadata? meta;
  final ToolRun? run;
  final ToolApprovalRequest? pending;
  late final WorkspaceStepPhase phase;

  bool get isShell => part.toolName == 'shell';

  /// A command the model gave no description for (older messages, or a model
  /// that skipped it). Its title is only "Run command", so the command itself
  /// stays in view under it in every state.
  bool get undescribedCommand =>
      isShell &&
      (part.arguments['description'] ?? '').toString().trim().isEmpty &&
      command.trim().isNotEmpty;
  String get command => workspaceCommandOf(part, meta: meta, run: run);
  int? get exitCode => meta?.exitCode ?? run?.exitCode;
  bool get byFullAccess => part.metadata?['toolPermission'] == 'fullAccess';

  /// Arguments are being written or the tool is at work.
  bool get busy =>
      phase == WorkspaceStepPhase.preparing ||
      phase == WorkspaceStepPhase.running;

  WorkspaceStepPhase _resolvePhase() {
    if (pending != null) return WorkspaceStepPhase.awaitingApproval;
    final status = meta?.status ?? '';
    if (status == 'denied') return WorkspaceStepPhase.denied;
    if (meta?.timedOut == true ||
        status == 'timeout' ||
        run?.status == ToolRunStatus.timedOut) {
      return WorkspaceStepPhase.timedOut;
    }
    if (meta?.cancelled == true ||
        status == 'cancelled' ||
        run?.status == ToolRunStatus.cancelled) {
      return WorkspaceStepPhase.stopped;
    }
    if (meta?.interrupted == true || status == 'interrupted') {
      return WorkspaceStepPhase.interrupted;
    }
    final code = exitCode;
    if (status == 'error' ||
        run?.status == ToolRunStatus.failed ||
        (isShell && code != null && code != 0)) {
      return WorkspaceStepPhase.failed;
    }
    if (run?.status == ToolRunStatus.running) return WorkspaceStepPhase.running;
    if (part.loading && status.isEmpty && run == null) {
      return part.inputStreaming
          ? WorkspaceStepPhase.preparing
          : WorkspaceStepPhase.running;
    }
    return WorkspaceStepPhase.done;
  }

  /// Error and warning steps colour their icon and title; others return null.
  Color? toneColor(BuildContext context) => switch (phase) {
    WorkspaceStepPhase.failed ||
    WorkspaceStepPhase.denied => Theme.of(context).colorScheme.error,
    WorkspaceStepPhase.timedOut ||
    WorkspaceStepPhase.interrupted => context.appColors.warning,
    _ => null,
  };

  IconData get icon => switch (phase) {
    WorkspaceStepPhase.failed => Lucide.CircleAlert,
    WorkspaceStepPhase.timedOut => Lucide.Timer,
    WorkspaceStepPhase.denied => Lucide.Ban,
    _ => workspaceToolIcon(part.toolName),
  };

  /// "48 lines", "12 items", "3 matches": what a finished file step found or
  /// wrote. Null for shell, edits (shown as +N −N) and unknown counts.
  String? countLabel(AppLocalizations l10n) {
    final count = meta?.count;
    return switch (part.toolName) {
      'write_file' => switch (workspaceWriteLineCount(part)) {
        final lines? => l10n.workspaceToolLines(lines),
        null => null,
      },
      'list_dir' when count != null => l10n.workspaceToolItems(count),
      'glob' when count != null => l10n.workspaceToolFileMatches(count),
      'grep' when count != null => l10n.workspaceToolContentMatches(count),
      _ => null,
    };
  }

  /// Trailing output lines kept under a failed or timed-out command.
  List<String> outputTail(int lines) {
    final all = workspaceOutputTailLines(part: part, meta: meta, run: run);
    var end = all.length;
    while (end > 0 && all[end - 1].trim().isEmpty) {
      end--;
    }
    return all.sublist(end > lines ? end - lines : 0, end);
  }
}

/// Resolves a workspace tool call's live state and rebuilds as it changes.
class WorkspaceStepBuilder extends StatelessWidget {
  const WorkspaceStepBuilder({
    super.key,
    required this.part,
    required this.conversationId,
    required this.builder,
    this.run,
  });

  final WorkspaceToolPart part;
  final String conversationId;
  final ToolRun? run;
  final Widget Function(BuildContext context, WorkspaceStepView view) builder;

  @override
  Widget build(BuildContext context) {
    ToolRun? liveRun = run;
    if (liveRun == null) {
      try {
        liveRun = context.watch<ToolRunRegistry>().of(
          part.id,
          conversationId: conversationId,
        );
      } on ProviderNotFoundException {
        liveRun = null;
      }
    }
    ToolApprovalRequest? pending;
    try {
      pending = context.select<ToolApprovalService, ToolApprovalRequest?>(
        (service) => service.pendingFor(
          toolCallId: part.id,
          conversationId: conversationId,
        ),
      );
    } on ProviderNotFoundException {
      pending = null;
    }
    WorkspaceStepView view() => WorkspaceStepView(
      part: part,
      conversationId: conversationId,
      run: liveRun,
      pending: pending,
    );
    if (liveRun == null) return builder(context, view());
    return ListenableBuilder(
      listenable: liveRun,
      builder: (context, _) => builder(context, view()),
    );
  }
}

TextStyle _statusStyle(Color color, {FontWeight? weight}) => TextStyle(
  fontSize: 12,
  color: color,
  fontWeight: weight,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// The right side of a step header: how it ended and how long it took, or
/// the timer and stop button of a command that is still running.
class WorkspaceStepTrailing extends StatelessWidget {
  const WorkspaceStepTrailing({super.key, required this.view});

  final WorkspaceStepView view;

  /// A finished command shorter than this shows no duration.
  static const int quietDurationMs = 2000;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final fg = chatSurfaceForegroundPalette(context);
    final duration = formatWorkspaceDuration(
      l10n,
      workspaceDurationMs(view.meta, view.run),
    );

    Widget text(
      List<String> pieces,
      Color color, {
      Key? key,
      FontWeight? weight,
    }) {
      final label = pieces.where((piece) => piece.isNotEmpty).join(' · ');
      if (label.isEmpty) return const SizedBox.shrink();
      return Text(
        key: key,
        label,
        style: _statusStyle(color, weight: weight),
      );
    }

    switch (view.phase) {
      case WorkspaceStepPhase.preparing:
        return const SizedBox.shrink();
      case WorkspaceStepPhase.awaitingApproval:
        return text(
          [l10n.workspaceToolAwaitingApproval],
          fg.accent,
          weight: AppFontWeights.semibold,
        );
      case WorkspaceStepPhase.running:
        final run = view.run;
        if (run == null) return const SizedBox.shrink();
        return _RunningControls(run: run);
      case WorkspaceStepPhase.done:
        final added = view.meta?.added;
        final removed = view.meta?.removed;
        final autoRun = view.byFullAccess ? l10n.toolApprovalByFullAccess : '';
        if (view.part.toolName == 'edit_file' &&
            added != null &&
            removed != null) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (autoRun.isNotEmpty) ...[
                text([autoRun], fg.muted),
                const SizedBox(width: 6),
              ],
              WorkspaceAddedRemovedCounts(added: added, removed: removed),
            ],
          );
        }
        final elapsed = view.meta?.durationMs ?? 0;
        return text(
          [
            autoRun,
            if (view.isShell)
              elapsed >= quietDurationMs ? duration : ''
            else
              view.countLabel(l10n) ?? '',
          ],
          fg.body,
          key: WorkspaceStatusBadge.completedKey,
        );
      case WorkspaceStepPhase.failed:
        final code = view.exitCode;
        return text(
          view.isShell && code != null
              ? [l10n.workspaceToolExitCode(code), duration]
              : [l10n.workspaceToolSectionError],
          cs.error,
          key: WorkspaceStatusBadge.exitErrorKey,
        );
      case WorkspaceStepPhase.timedOut:
        return text(
          [l10n.workspaceToolTimeout, duration],
          context.appColors.warning,
          key: WorkspaceStatusBadge.timeoutKey,
        );
      case WorkspaceStepPhase.stopped:
        return text(
          [l10n.workspaceToolCancelled, duration],
          fg.body,
          key: WorkspaceStatusBadge.cancelledKey,
        );
      case WorkspaceStepPhase.interrupted:
        return text(
          [l10n.workspaceToolInterrupted, duration],
          context.appColors.warning,
          key: WorkspaceStatusBadge.interruptedKey,
        );
      case WorkspaceStepPhase.denied:
        return text(
          [l10n.workspaceToolDenied],
          cs.error,
          key: WorkspaceStatusBadge.deniedKey,
        );
    }
  }
}

/// Timer and stop button of a running command. Both stay hidden for the first
/// two seconds so a quick command does not flash them, and their width is
/// reserved from the start so the title never rewraps when they appear.
class _RunningControls extends StatefulWidget {
  const _RunningControls({required this.run});

  final ToolRun run;

  @override
  State<_RunningControls> createState() => _RunningControlsState();
}

class _RunningControlsState extends State<_RunningControls> {
  Timer? _ticker;

  Duration get _elapsed => DateTime.now().difference(widget.run.startedAt);

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final elapsed = _elapsed;
    final shown =
        elapsed.inMilliseconds >= WorkspaceStepTrailing.quietDurationMs;
    return Visibility(
      visible: shown,
      maintainSize: true,
      maintainAnimation: true,
      maintainState: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 34),
            child: Text(
              key: WorkspaceStatusBadge.elapsedKey,
              formatWorkspaceElapsed(elapsed),
              textAlign: TextAlign.end,
              style: _statusStyle(fg.body),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: l10n.workspaceToolStop,
            child: Semantics(
              button: true,
              label: l10n.workspaceToolStop,
              child: IosCardPress(
                key: WorkspaceStatusBadge.stopKey,
                onTap: () {
                  final runtime = maybeRead<WorkspaceRuntimeProvider>(
                    context,
                  )?.runtime;
                  unawaited(runtime?.cancel(widget.run.runtimeRunId));
                },
                baseColor: _workspaceTonalFill(context),
                borderRadius: BorderRadius.circular(14),
                padding: EdgeInsets.zero,
                child: SizedBox.square(
                  dimension: 28,
                  child: Icon(Lucide.Square, size: 12, color: fg.strong),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a step shows under its title. Successful steps show nothing: the
/// title says what was done, and the detail sheet has the rest.
class WorkspaceStepBody extends StatelessWidget {
  const WorkspaceStepBody({super.key, required this.view});

  static const ValueKey<String> installButtonKey = ValueKey<String>(
    'workspace-tool-install',
  );
  static const ValueKey<String> typingKey = ValueKey<String>(
    'workspace-tool-typing',
  );
  static const ValueKey<String> outputKey = ValueKey<String>(
    'workspace-tool-output',
  );

  final WorkspaceStepView view;

  /// Whether [view] has anything to show under the title.
  static bool shows(WorkspaceStepView view, AppLocalizations l10n) {
    switch (view.phase) {
      case WorkspaceStepPhase.preparing:
        return view.isShell;
      case WorkspaceStepPhase.awaitingApproval:
        return true;
      case WorkspaceStepPhase.running:
        return view.isShell;
      case WorkspaceStepPhase.done:
      case WorkspaceStepPhase.stopped:
        return view.undescribedCommand;
      case WorkspaceStepPhase.timedOut:
      case WorkspaceStepPhase.interrupted:
        return view.isShell && view.command.trim().isNotEmpty;
      case WorkspaceStepPhase.failed:
        return (view.isShell && view.command.trim().isNotEmpty) ||
            workspaceErrorMessage(view.part, view.meta, l10n: l10n) != null;
      case WorkspaceStepPhase.denied:
        return view.undescribedCommand ||
            workspaceErrorMessage(view.part, view.meta, l10n: l10n) != null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final command = view.command.trim();
    final commandLine = !view.isShell || command.isEmpty
        ? null
        : Text(
            command.split('\n').first,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 17 / 12,
              fontFamily: workspaceCodeFontFamily(context),
              color: fg.body,
            ),
          );
    Widget column(List<Widget?> children) {
      final shown = children.nonNulls.toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, child) in shown.indexed) ...[
            if (index > 0) const SizedBox(height: 6),
            child,
          ],
        ],
      );
    }

    switch (view.phase) {
      case WorkspaceStepPhase.preparing:
        return _CommandTyping(key: typingKey, text: view.command);
      case WorkspaceStepPhase.awaitingApproval:
        return _ApprovalBody(view: view);
      case WorkspaceStepPhase.running:
        final tail = view.run == null ? const <String>[] : view.outputTail(2);
        return column([
          commandLine,
          if (view.run != null)
            _OutputBox(
              key: outputKey,
              lines: tail,
              rows: 2,
              placeholder: l10n.workspaceToolWaitingOutput,
            ),
        ]);
      case WorkspaceStepPhase.done:
      case WorkspaceStepPhase.stopped:
        return column([if (view.undescribedCommand) commandLine]);
      case WorkspaceStepPhase.timedOut:
      case WorkspaceStepPhase.interrupted:
        final tail = view.outputTail(2);
        return column([
          commandLine,
          if (tail.isNotEmpty) _OutputBox(key: outputKey, lines: tail),
        ]);
      case WorkspaceStepPhase.failed:
      case WorkspaceStepPhase.denied:
        final failed = view.phase == WorkspaceStepPhase.failed;
        final tail = failed && view.isShell
            ? view.outputTail(3)
            : const <String>[];
        final environmentMissing = view.meta?.code == 'environment_not_ready';
        final error = tail.isEmpty && !environmentMissing
            ? workspaceErrorMessage(view.part, view.meta, l10n: l10n)
            : null;
        return column([
          if (failed || view.undescribedCommand) commandLine,
          if (tail.isNotEmpty)
            _OutputBox(key: outputKey, lines: tail, error: true),
          if (error != null)
            Text(
              error,
              style: TextStyle(fontSize: 12, height: 1.4, color: fg.body),
            ),
          if (environmentMissing)
            _EnvironmentNotice(
              onInstall: () => WorkspaceNavigation.openEnvironmentPage(context),
            ).animate().fadeIn(duration: 200.ms),
        ]);
    }
  }
}

Color _workspaceTonalFill(BuildContext context) {
  final theme = Theme.of(context);
  return theme.colorScheme.onSurface.withValues(
    alpha: theme.brightness == Brightness.dark ? 0.12 : 0.08,
  );
}

/// The command as the model types it: its first line so far and a caret.
///
/// It sits exactly where the finished command will, in the same type and at
/// the same height, so nothing is swapped or moved when the command is done.
class _CommandTyping extends StatelessWidget {
  const _CommandTyping({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final fg = chatSurfaceForegroundPalette(context);
    final caret = Container(
      width: 6,
      height: 12,
      decoration: BoxDecoration(
        color: fg.muted,
        borderRadius: BorderRadius.circular(1.5),
      ),
    );
    final line = text.trimLeft().split('\n').first;
    return SizedBox(
      height: 17,
      child: Row(
        children: [
          if (line.isNotEmpty) ...[
            Flexible(
              child: Text(
                line,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 17 / 12,
                  fontFamily: workspaceCodeFontFamily(context),
                  color: fg.body,
                ),
              ),
            ),
            const SizedBox(width: 2),
          ],
          MediaQuery.disableAnimationsOf(context)
              ? caret
              : caret
                    .animate(
                      onPlay: (controller) => controller.repeat(reverse: true),
                    )
                    .fade(begin: 1, end: 0.15, duration: 520.ms),
        ],
      ),
    );
  }
}

/// The last lines a command printed. With [rows] the box keeps that many
/// lines of height whatever it holds, so live output does not resize the step.
class _OutputBox extends StatelessWidget {
  const _OutputBox({
    super.key,
    required this.lines,
    this.rows,
    this.placeholder,
    this.error = false,
  });

  final List<String> lines;
  final int? rows;
  final String? placeholder;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final fg = chatSurfaceForegroundPalette(context);
    final cs = Theme.of(context).colorScheme;
    final rowCount = rows ?? lines.length;
    final waiting = lines.isEmpty && placeholder != null;
    final shown = waiting ? [placeholder!] : lines;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: error
            ? cs.error.withValues(alpha: 0.08)
            : _workspaceQuietFill(context),
        borderRadius: BorderRadius.circular(8),
      ),
      // One Text per line: an over-long line is cut with an ellipsis instead
      // of wrapping and pushing the lines after it out of the box.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < rowCount; i++)
            Text(
              i < shown.length ? shown[i] : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 17 / 12,
                fontFamily: waiting ? null : workspaceCodeFontFamily(context),
                color: fg.body,
              ),
            ),
        ],
      ),
    );
  }
}

class _EnvironmentNotice extends StatelessWidget {
  const _EnvironmentNotice({required this.onInstall});

  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.workspaceToolEnvironmentNotReady,
            style: TextStyle(fontSize: 12, height: 1.35, color: fg.body),
          ),
        ),
        const SizedBox(width: 8),
        IosTileButton(
          key: WorkspaceStepBody.installButtonKey,
          icon: Lucide.Download,
          label: l10n.workspaceToolInstall,
          backgroundColor: fg.accent,
          onTap: onInstall,
        ),
      ],
    );
  }
}

/// A step waiting for the user: the whole command, then Deny and Allow.
///
/// The step title is the model's own description and may not match what the
/// command does, so the command is never cut short here.
class _ApprovalBody extends StatelessWidget {
  const _ApprovalBody({required this.view});

  final WorkspaceStepView view;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final request = view.pending!;
    final part = view.part;
    // What is being authorized: the command, or the path a file tool wants
    // to reach. A search's pattern is already in the step title.
    final target = view.isShell
        ? view.command
        : switch (request.requestedPath?.trim() ?? '') {
            final path when path.isNotEmpty => path,
            _ => workspacePathOf(part, meta: view.meta),
          };
    final note = TextStyle(fontSize: 12, height: 1.4, color: fg.body);
    return Column(
      key: WorkspaceStatusBadge.approvalKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (target.trim().isNotEmpty)
          WorkspaceCommandBox(text: target.trim(), shell: view.isShell),
        if (request.realTarget != null &&
            request.realTarget != request.requestedPath) ...[
          const SizedBox(height: 6),
          Text(
            '${l10n.toolApprovalRequestedPath}: ${request.requestedPath}',
            style: note,
          ),
          Text(
            '${l10n.toolApprovalRealTarget}: ${request.realTarget}',
            style: note,
          ),
        ],
        if (const {'list_dir', 'glob', 'grep'}.contains(part.toolName)) ...[
          const SizedBox(height: 6),
          Text(
            l10n.toolApprovalScopeOnce,
            style: note.copyWith(color: fg.muted),
          ),
        ],
        const SizedBox(height: 8),
        ToolApprovalActions(
          request: request,
          conversationId: view.conversationId,
        ),
      ],
    );
  }
}

/// The command (or path) a tool wants approved, on a quiet translucent block.
///
/// A long command keeps its first five and last two lines in view and folds
/// only the middle: what is risky tends to sit at the end of a long script.
class WorkspaceCommandBox extends StatefulWidget {
  const WorkspaceCommandBox({super.key, required this.text, this.shell = true});

  static const ValueKey<String> foldKey = ValueKey<String>(
    'workspace-tool-command-fold',
  );
  static const int foldAbove = 8;
  static const int headLines = 5;
  static const int tailLines = 2;

  final String text;

  /// Shell commands get a prompt mark and a heavier program name.
  final bool shell;

  @override
  State<WorkspaceCommandBox> createState() => _WorkspaceCommandBoxState();
}

class _WorkspaceCommandBoxState extends State<WorkspaceCommandBox> {
  bool _expanded = false;

  @override
  void didUpdateWidget(WorkspaceCommandBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _expanded = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final style = TextStyle(
      fontSize: 12,
      height: 1.5,
      fontFamily: workspaceCodeFontFamily(context),
      color: fg.body.withValues(alpha: 1),
    );
    final lines = const LineSplitter().convert(widget.text);
    final folded = !_expanded && lines.length > WorkspaceCommandBox.foldAbove;
    final head = folded
        ? lines.sublist(0, WorkspaceCommandBox.headLines).join('\n')
        : widget.text;

    final split = widget.shell ? _programPattern.firstMatch(head) : null;
    Widget block(InlineSpan span) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Text.rich(span, style: style),
    );
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _workspaceQuietFill(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          block(
            TextSpan(
              children: [
                if (widget.shell)
                  TextSpan(
                    text: r'$ ',
                    style: TextStyle(color: fg.muted),
                  ),
                if (split == null)
                  TextSpan(text: head)
                else ...[
                  TextSpan(
                    text: split[1],
                    style: TextStyle(fontWeight: AppFontWeights.semibold),
                  ),
                  TextSpan(text: split[2]),
                ],
              ],
            ),
          ),
          if (folded) ...[
            IosCardPress(
              key: WorkspaceCommandBox.foldKey,
              onTap: () => setState(() => _expanded = true),
              baseColor: Colors.transparent,
              borderRadius: BorderRadius.zero,
              pressedScale: 1,
              padding: EdgeInsets.zero,
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border.symmetric(
                    horizontal: BorderSide(color: fg.divider),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Lucide.UnfoldVertical, size: 14, color: fg.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.workspaceToolShowHiddenLines(
                          lines.length -
                              WorkspaceCommandBox.headLines -
                              WorkspaceCommandBox.tailLines,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: AppFontWeights.semibold,
                          color: fg.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            block(
              TextSpan(
                text: lines
                    .sublist(lines.length - WorkspaceCommandBox.tailLines)
                    .join('\n'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

final _programPattern = RegExp(r'^(\S+)([\s\S]*)$');

/// Deny and Allow for a pending tool call, with the rarer answers under "…".
/// Only Allow is filled; every layer is a translucent overlay so the row sits
/// on any bubble style or chat wallpaper.
class ToolApprovalActions extends StatelessWidget {
  const ToolApprovalActions({
    super.key,
    required this.request,
    required this.conversationId,
  });

  static const ValueKey<String> moreKey = ValueKey<String>(
    'tool-approval-more',
  );
  static const ValueKey<String> denyKey = ValueKey<String>(
    'tool-approval-deny',
  );
  static const ValueKey<String> allowKey = ValueKey<String>(
    'tool-approval-allow',
  );
  static const ValueKey<String> denyWithReasonKey = ValueKey<String>(
    'tool-approval-deny-with-reason',
  );
  static const ValueKey<String> fullAccessKey = ValueKey<String>(
    'tool-approval-full-access',
  );

  final ToolApprovalRequest request;
  final String conversationId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fg = chatSurfaceForegroundPalette(context);
    final approvals = context.read<ToolApprovalService>();
    final onAccent = fg.accent.withValues(alpha: 1).computeLuminance() > 0.5
        ? Colors.black.withValues(alpha: 0.87)
        : Colors.white;

    Widget button({
      required Key key,
      required String label,
      required Color background,
      required Color foreground,
      required VoidCallback onTap,
      IconData? icon,
    }) => Semantics(
      button: true,
      child: IosCardPress(
        key: key,
        onTap: onTap,
        baseColor: background,
        borderRadius: BorderRadius.circular(10),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: foreground),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: AppFontWeights.semibold,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Row(
      children: [
        Builder(
          builder: (anchorContext) => Tooltip(
            message: l10n.workspaceToolApprovalMore,
            child: IosIconButton(
              key: moreKey,
              icon: Lucide.Ellipsis,
              size: 16,
              minSize: 34,
              padding: const EdgeInsets.all(9),
              color: fg.body,
              semanticLabel: l10n.workspaceToolApprovalMore,
              onTap: () {
                final box = anchorContext.findRenderObject() as RenderBox?;
                unawaited(
                  showAdaptiveActionMenu(
                    context,
                    anchor: box == null
                        ? Offset.zero
                        : box.localToGlobal(Offset(0, box.size.height)),
                    items: [
                      ActionSheetItem(
                        key: denyWithReasonKey,
                        icon: Lucide.MessageSquare,
                        label: l10n.toolApprovalDenyWithReason,
                        onTap: () => showToolApprovalDenyDialog(
                          context,
                          approvals,
                          request.toolCallId,
                          conversationId: request.conversationId,
                        ),
                      ),
                      if (request.allowFullAccess)
                        ActionSheetItem(
                          key: fullAccessKey,
                          icon: Lucide.ShieldAlert,
                          label: l10n.toolApprovalSwitchToFullAccess,
                          subtitle: fullAccessScopeHint(
                            context,
                            conversationId,
                          ),
                          onTap: () => unawaited(
                            setToolPermissionFromUi(
                              context,
                              conversationId,
                              ToolPermissionMode.fullAccess,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              button(
                key: denyKey,
                label: l10n.workspaceToolDeny,
                background: _workspaceTonalFill(context),
                foreground: fg.strong,
                onTap: () => approvals.deny(
                  request.toolCallId,
                  conversationId: request.conversationId,
                ),
              ),
              button(
                key: allowKey,
                label: l10n.workspaceToolApprove,
                icon: Lucide.Check,
                background: fg.accent,
                foreground: onAccent,
                onTap: () => approvals.approve(
                  request.toolCallId,
                  conversationId: request.conversationId,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> showWorkspaceFileList(
  BuildContext context, {
  required List<WorkspaceToolFile> files,
  required String title,
  String? conversationId,
}) {
  final list = ListView.separated(
    padding: const EdgeInsets.all(16),
    itemCount: files.length,
    separatorBuilder: (_, _) => const SizedBox(height: 8),
    itemBuilder: (_, index) {
      final file = files[index];
      final path = file.path;
      // Stored tool paths may come from a different operating system.
      final pathContext =
          p.windows.isAbsolute(path) && !p.windows.isRootRelative(path)
          ? p.windows
          : p.posix;
      final basename = pathContext.basename(path);
      return Align(
        alignment: Alignment.centerLeft,
        child: WorkspaceFileChip(
          path: path,
          displayName: basename.isEmpty ? path : basename,
          parentPath: pathContext.dirname(path),
          previewTitle: path,
          link: file.link,
          isDirectory: file.isDirectory,
          conversationId: conversationId,
        ),
      );
    },
  );
  if (useDesktopWorkspaceLayout(context)) {
    return showAppDialog<void>(
      context,
      maxWidth: 760,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            AppDialogHeader(title: title),
            Expanded(child: list),
          ],
        ),
      ),
    );
  }
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(title),
          leading: IosIconButton(
            icon: Lucide.ArrowLeft,
            semanticLabel: AppLocalizations.of(context)!.workspacePreviewBack,
            onTap: () => Navigator.of(context).pop(),
          ),
        ),
        body: list,
      ),
    ),
  );
}
