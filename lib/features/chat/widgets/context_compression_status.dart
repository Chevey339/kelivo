import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/models/compress_context_options.dart';
import '../../../core/models/context_compression_task.dart';
import '../../../core/services/logging/log_redactor.dart';
import '../../../core/services/network/provider_http_exception.dart'
    show providerJsonErrorReason;
import '../../../utils/utf16_safe_cut.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/models/provider_oauth.dart';
import '../../provider/utils/oauth_failure_summary.dart';

bool compressionShowsDivider(ContextCompressionTask task) =>
    switch (task.phase) {
      CompressionPhase.waiting ||
      CompressionPhase.preparing ||
      CompressionPhase.summarizing ||
      CompressionPhase.merging ||
      CompressionPhase.review ||
      CompressionPhase.applying ||
      CompressionPhase.failed ||
      CompressionPhase.interrupted => true,
      _ => false,
    };

String compressionDividerLabel(
  AppLocalizations l10n,
  ContextCompressionTask task, {
  bool waitingForApproval = false,
}) => switch (task.phase) {
  CompressionPhase.review => l10n.contextTaskReview,
  CompressionPhase.preparing => l10n.contextTaskPreparing,
  CompressionPhase.applying => l10n.contextTaskApplying,
  CompressionPhase.waiting =>
    waitingForApproval
        ? l10n.compressTaskWaitingApproval
        : l10n.compressTaskWaiting,
  CompressionPhase.merging => l10n.compressTaskMerging,
  CompressionPhase.failed ||
  CompressionPhase.interrupted => l10n.contextDividerFailed,
  _ => l10n.contextDividerRunning,
};

String compressionStatusLabel(
  AppLocalizations l10n,
  ContextCompressionTask task,
) => switch (task.phase) {
  CompressionPhase.review => l10n.contextTaskReview,
  CompressionPhase.interrupted =>
    task.checkpoint != null
        ? l10n.compressionProgressAvailable(task.completedParts)
        : l10n.contextTaskInterrupted,
  CompressionPhase.cancelled => l10n.contextTaskCancelled,
  CompressionPhase.completed => l10n.contextTaskCompleted,
  _ => compressionDividerLabel(l10n, task),
};

String compressionFailureLabel(
  AppLocalizations l10n,
  ContextCompressionTask task,
) {
  final message = task.error == null
      ? compressionStatusLabel(l10n, task)
      : compressionErrorLabel(l10n, task.error!);
  return task.checkpoint != null &&
          task.error != null &&
          task.completedParts > 0
      ? '$message · ${l10n.compressionProgressAvailable(task.completedParts)}'
      : message;
}

final _exceptionPrefix = RegExp(
  r'^(?:(?:HttpException|Exception|Bad state|StateError|Invalid argument\(s\)):\s*)+',
);
final _httpFailure = RegExp(
  r'^HTTP\s+([45]\d{2})\b[:\s-]*',
  caseSensitive: false,
);
final _providerFailure = RegExp(
  r'^Provider error(?: \(([^)]+)\))?:\s*',
  caseSensitive: false,
);
final _networkFailure = RegExp(
  r'^(?:SocketException|HandshakeException|TlsException|Failed host lookup)|'
  r'connection (?:reset|refused|closed|aborted)|network is unreachable|'
  r'clientexception with socketexception|dioexception \[(connection error|connection timeout|send timeout|receive timeout|bad certificate)\]|^network (?:error|interrupted|unavailable)',
  caseSensitive: false,
);
final _storageFailure = RegExp(
  r'^(?:SQLITE_[A-Z]+|SqliteException|FileSystemException|PathNotFoundException|PathAccessException|DatabaseException)\b',
  caseSensitive: false,
);

final _oauthFailure = RegExp(
  r'^OAuth: (\w+)((?: \[\w+\])*)(?: \(HTTP (\d{3})\))?(?:\n([\s\S]+))?$',
);
final _protocolFailure = RegExp(
  r'^(?:Response blocked\b|Gemini (?:function call|response generation) failed\b|Invalid JSON:)',
);
final _settingCode = RegExp(r'^[a-z_]+(?::[\w-]+)?$');

String _normalizedError(String raw) => truncateHeadTailUtf16Safe(
  raw,
  8192,
  marker: ' … ',
).trim().replaceFirst(_exceptionPrefix, '');

String? _oauthReason(AppLocalizations l, String error) {
  final match = _oauthFailure.matchAsPrefix(error);
  if (match == null) return null;
  final kind = ProviderOAuthFailure.values.asNameMap()[match[1]];
  if (kind == null) return null;
  final tags = match[2] ?? '';
  final transport = ProviderOAuthTransportFailure.values
      .where((v) => tags.contains('[${v.name}]'))
      .firstOrNull;
  final status = int.tryParse(match[3] ?? '');
  final detail = match[4]?.trim() ?? '';
  final failure = ProviderOAuthException(
    kind,
    statusCode: status,
    transportFailure: transport,
  );
  final source = status != null
      ? l.compressionHttpSource(status)
      : transport != null || kind == ProviderOAuthFailure.network
      ? l.compressionNetworkSource
      : l.oauthLogin;
  return '$source · ${detail.isEmpty ? oauthFailureSummary(l, failure) : _diagnosticLine(detail)}';
}

String _diagnosticLine(String message) {
  final redacted = LogRedactor.redactBody(LogRedactor.redactUrl(message));
  final line = redacted.trim().replaceAll(RegExp(r'\s+'), ' ');
  return line.length <= 180 ? line : '${truncateHeadUtf16Safe(line, 179)}…';
}

String _providerReason(String body) {
  final message = providerJsonErrorReason(body);
  if (message != null) return _diagnosticLine(message);
  if (body.isEmpty ||
      body.startsWith('{') ||
      body.startsWith('<') ||
      RegExp(r'^\[\s*(?:[{"\[]|$)').hasMatch(body)) {
    return '';
  }
  return _diagnosticLine(body);
}

String compressionErrorLabel(
  AppLocalizations l10n,
  String rawError, {
  bool localOperation = false,
}) {
  // Large HTTP bodies are kept intact for copying. Only inspect a bounded excerpt
  // when building the timeline, status bar, or notification.
  final error = _normalizedError(rawError);
  final http = _httpFailure.matchAsPrefix(error);
  if (http != null) {
    final status = int.parse(http[1]!);
    final source = l10n.compressionHttpSource(status);
    final detail = _providerReason(error.substring(http.end).trim());
    if (detail.isNotEmpty) return '$source · $detail';
    final fallback = switch (status) {
      401 => l10n.compressionHttpAuthFailed,
      403 => l10n.compressionHttpDenied,
      413 => l10n.compressionProviderContextRejected,
      429 => l10n.oauthRateLimited,
      >= 500 => l10n.compressionHttpUnavailable,
      _ => '',
    };
    return fallback.isEmpty ? source : '$source · $fallback';
  }
  final provider = _providerFailure.matchAsPrefix(error);
  if (provider != null) {
    final reason = _providerReason(error.substring(provider.end).trim());
    final detail = reason.isNotEmpty
        ? reason
        : _diagnosticLine(provider[1] ?? '');
    return detail.isEmpty
        ? l10n.compressionProviderSource
        : '${l10n.compressionProviderSource} · $detail';
  }
  final auth = _oauthReason(l10n, error);
  if (auth != null) return auth;
  if (_protocolFailure.hasMatch(error)) {
    return '${l10n.compressionProviderSource} · ${_diagnosticLine(error)}';
  }
  String local(String reason) => '${l10n.compressionLocalSource} · $reason';
  if (_storageFailure.hasMatch(error)) {
    return local(_diagnosticLine(error.split('\n').first));
  }
  final network = _networkFailure.firstMatch(error);
  if (network != null) {
    final cause = switch (network[1]?.toLowerCase()) {
      'connection timeout' => l10n.oauthConnectionTimeout,
      'send timeout' => l10n.oauthSendTimeout,
      'receive timeout' => l10n.oauthReceiveTimeout,
      'bad certificate' => l10n.oauthTlsError,
      _ when error.toLowerCase().contains('failed host lookup') =>
        l10n.oauthDnsError,
      _ => _diagnosticLine(error),
    };
    return '${l10n.compressionNetworkSource} · $cause';
  }
  final code = _settingCode.hasMatch(error) ? error : '';
  if (error == 'compression_invalid_settings') {
    return local(l10n.compressionInvalidSettings);
  }
  final timeout = RegExp(r'^request_timeout:(\d+)$').firstMatch(error);
  if (timeout != null) {
    final microseconds = int.tryParse(timeout.group(1)!);
    if (microseconds != null) {
      final minutes = microseconds / Duration.microsecondsPerMinute;
      return l10n.compressionRequestTimedOut(
        minutes == minutes.truncateToDouble() ? minutes.toInt() : minutes,
      );
    }
  }
  if (code == 'native_compaction_originals_unavailable') {
    return l10n.compressionNativeOriginalsUnavailable;
  }
  if (code == 'native_compaction_scope_changed') {
    return l10n.compressionNativeScopeChanged;
  }
  if (code == 'native_compaction_input_overridden') {
    return local(l10n.compressionNativeInputOverride);
  }
  if (code == 'native_compaction_llamacpp') {
    return l10n.llamaCppNativeCompression;
  }
  if (code == 'native_compaction_unavailable') {
    return l10n.compressionNativeHint;
  }
  if (code == 'native_compaction_missing' ||
      code == 'native_compaction_incomplete') {
    return l10n.compressionNativeIncomplete;
  }
  if (code == 'compression_near_limit') {
    return l10n.compressionNearLimit;
  }
  if (RegExp(
    r'compression_incomplete:(length|max_tokens|max_output_tokens|max_token)\b',
  ).hasMatch(code)) {
    return l10n.compressionTruncated;
  }
  if (RegExp(
    r'compression_incomplete:(content_filter|refusal|safety|blocked|recitation)\b',
  ).hasMatch(code)) {
    return l10n.compressionModelRefused;
  }
  if (code == 'compression_incomplete' ||
      code.startsWith('compression_incomplete:')) {
    return l10n.compressionIncomplete;
  }
  if (code == 'compression_reference_changed') {
    return l10n.compressionReferenceChanged;
  }
  if (code == 'compression_target_not_reached') {
    return l10n.compressionTargetNotReached;
  }
  if (code == 'compression_template_missing') {
    return local(l10n.compressionTemplateMissing);
  }
  if (code == 'context_budget_exceeded') return l10n.compressOverSnack;
  if (code == 'summary_not_smaller') {
    return l10n.contextSummaryNotSmaller;
  }
  if (code == 'context_changed') return l10n.compressStaleSnack;
  if (code == 'no_messages') return l10n.compressContextNoMessages;
  if (code == 'empty_summary') return l10n.compressContextEmptySummary;
  if (code == 'no_model') return local(l10n.compressContextNoModel);
  if (code == 'no_conversation' || code == 'conversation_not_found') {
    return l10n.compressContextNoConversation;
  }
  if (code == 'in_flight') return l10n.contextTaskWait;
  if (error == 'interrupted') return l10n.contextTaskInterrupted;
  if (!localOperation && isCompressionCapacityError(error)) {
    return l10n.compressionProviderContextRejected;
  }
  final lower = error.toLowerCase();
  if (lower.startsWith('timeoutexception') || lower.contains('timed out')) {
    return l10n.oauthRequestTimeout;
  }
  final detail = _diagnosticLine(error);
  if (detail.isEmpty) return l10n.compressContextFailed;
  return localOperation
      ? local(detail)
      : '${l10n.compressionUnknownSource} · $detail';
}

/// The setting the user can change to address a failed compression. Kept
/// separate from the displayed copy so all entry points offer the same action.
enum CompressionRecoveryTarget {
  model,
  template,
  range,
  nativeMode;

  String label(AppLocalizations l10n) => switch (this) {
    model => l10n.compressContextModelLabel,
    template => l10n.compressionTemplate,
    range => l10n.compressionManualRange,
    nativeMode => l10n.compressionMethod,
  };
}

CompressionRecoveryTarget? compressionRecoveryTarget(
  String? error, {
  bool native = false,
}) {
  if (error == null) return null;
  final reason = _normalizedError(error);
  if (!_settingCode.hasMatch(reason)) {
    if (_storageFailure.hasMatch(reason) ||
        _networkFailure.hasMatch(reason) ||
        _oauthFailure.hasMatch(reason)) {
      return null;
    }
    return !native && isCompressionCapacityError(reason)
        ? CompressionRecoveryTarget.model
        : null;
  }
  if (reason == 'native_compaction_llamacpp' ||
      reason == 'native_compaction_unavailable' ||
      reason == 'native_compaction_originals_unavailable') {
    return CompressionRecoveryTarget.nativeMode;
  }
  if (const {
    'no_messages',
    'context_budget_exceeded',
    'compression_target_not_reached',
    'summary_not_smaller',
  }.contains(reason)) {
    return CompressionRecoveryTarget.range;
  }
  if (native) return null;
  if (reason == 'compression_template_missing') {
    return CompressionRecoveryTarget.template;
  }
  if (reason.startsWith('compression_incomplete:') ||
      const {
        'compression_incomplete',
        'empty_summary',
        'no_model',
      }.contains(reason) ||
      isCompressionCapacityError(reason)) {
    return CompressionRecoveryTarget.model;
  }
  return null;
}

bool compressionRetryFirst(CompressionRecoveryTarget? target) => target == null;

List<({String label, VoidCallback onTap})> compressionRecoveryActions(
  AppLocalizations l10n, {
  required String? error,
  required bool native,
  required VoidCallback onRetry,
  required VoidCallback onAdjust,
  bool resumable = false,
}) {
  final target = compressionRecoveryTarget(error, native: native);
  final retry = (
    label: resumable
        ? l10n.backupPageForwardCompatContinue
        : l10n.compressTaskRetry,
    onTap: onRetry,
  );
  final adjust = (
    label: target?.label(l10n) ?? l10n.compressTaskAdjustRetry,
    onTap: onAdjust,
  );
  return compressionRetryFirst(target) ? [retry, adjust] : [adjust, retry];
}

enum ContextTaskIndicator { running, failed, paused }

ContextTaskIndicator? contextTaskIndicator(
  ContextCompressionTask? task, {
  required bool inputPaused,
}) {
  if (task != null && task.active && task.phase != CompressionPhase.review) {
    return ContextTaskIndicator.running;
  }
  if (task?.phase == CompressionPhase.review) {
    return ContextTaskIndicator.paused;
  }
  if (task != null && compressionShowsDivider(task)) {
    return ContextTaskIndicator.failed;
  }
  return inputPaused ? ContextTaskIndicator.paused : null;
}

class ContextTaskStatusIcon extends StatelessWidget {
  const ContextTaskStatusIcon({super.key, required this.status});
  final ContextTaskIndicator status;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final label = switch (status) {
      ContextTaskIndicator.running => l10n.contextDividerRunning,
      ContextTaskIndicator.failed => l10n.contextDividerFailed,
      ContextTaskIndicator.paused => l10n.chatInputBarQueuedPaused,
    };
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        child: status == ContextTaskIndicator.running
            ? SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: cs.onSurfaceVariant,
                ),
              )
            : Icon(
                status == ContextTaskIndicator.failed
                    ? LucideIcons.circleAlert
                    : LucideIcons.pause,
                size: 16,
                color: status == ContextTaskIndicator.failed
                    ? cs.error
                    : cs.onSurfaceVariant,
              ),
      ),
    );
  }
}
