import 'dart:async';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import 'local_tools_service.dart';

/// Result of a tool approval request.
class ToolApprovalResult {
  final bool approved;
  final bool byFullAccess;
  final String? denyReason;

  const ToolApprovalResult({
    required this.approved,
    this.denyReason,
    this.byFullAccess = false,
  });

  factory ToolApprovalResult.approved({bool byFullAccess = false}) =>
      ToolApprovalResult(approved: true, byFullAccess: byFullAccess);
  factory ToolApprovalResult.denied([String? reason]) =>
      ToolApprovalResult(approved: false, denyReason: reason);
}

typedef _PendingKey = ({String scope, String toolCallId});

/// A pending approval request for an MCP tool call.
class ToolApprovalRequest {
  final String toolCallId;
  final String toolName;
  final bool allowFullAccess;
  final Map<String, dynamic> arguments;
  final String? conversationId;
  final String? workspaceId;
  final String? assistantId;
  final String? requestedPath;
  final String? realTarget;

  /// Asked before the app closed, so no tool handler waits for the answer.
  final bool restored;
  final Completer<ToolApprovalResult> _completer;

  ToolApprovalRequest({
    required this.toolCallId,
    required this.toolName,
    this.allowFullAccess = true,
    required this.arguments,
    this.conversationId,
    this.workspaceId,
    this.assistantId,
    this.requestedPath,
    this.realTarget,
    this.restored = false,
    required this._completer,
  });

  Future<ToolApprovalResult> get future => _completer.future;

  /// Tool-event metadata key that holds [toJson] while the call waits.
  static const metadataKey = 'pendingApproval';

  Map<String, dynamic> toJson() => {
    'allowFullAccess': allowFullAccess,
    'arguments': arguments,
    'workspaceId': ?workspaceId,
    'assistantId': ?assistantId,
    'requestedPath': ?requestedPath,
    'realTarget': ?realTarget,
  };

  bool _asksTheSameAs(ToolApprovalRequest other) =>
      const DeepCollectionEquality().equals(toJson(), other.toJson()) &&
      toolName == other.toolName;
}

/// Manages approval state for MCP tool calls that require user confirmation.
///
/// Flow:
/// 1. [requestApproval] is called from the tool handler when a tool needs approval.
///    It creates a [Completer], stores the request in [pendingRequests], and returns
///    the completer's future. The tool handler `await`s this future, blocking execution.
/// 2. The UI watches this service and shows approve/deny buttons.
/// 3. When the user taps approve/deny, [approve] or [deny] completes the completer,
///    unblocking the tool handler.
///
/// Storage is keyed by `(conversationId, toolCallId)` so two chats that share a
/// placeholder id such as `round-0:tool-1` keep independent Completers.
class ToolApprovalService extends ChangeNotifier {
  final Map<_PendingKey, ToolApprovalRequest> _pending = {};
  final Map<_PendingKey, (ToolApprovalRequest, ToolApprovalResult)> _answered =
      {};
  int _unscopedSeq = 0;

  /// Unmodifiable snapshot of pending approval requests.
  List<ToolApprovalRequest> get pendingRequests =>
      List<ToolApprovalRequest>.unmodifiable(_pending.values);

  /// Whether there are any pending approval requests.
  bool get hasPending => _pending.isNotEmpty;

  /// Check if a specific tool call is pending approval.
  ///
  /// When [conversationId] is omitted, any conversation with [toolCallId] counts.
  /// When it is provided, only that conversation (or an unscoped fail-safe) matches.
  bool isPending(String toolCallId, {String? conversationId}) {
    if (conversationId == null || conversationId.trim().isEmpty) {
      return _pending.values.any((req) => req.toolCallId == toolCallId);
    }
    return pendingFor(toolCallId: toolCallId, conversationId: conversationId) !=
        null;
  }

  /// A provider may reuse a fallback ID in a later turn. Only the active
  /// call with the matching tool name can present that request. App control
  /// also needs its reply to be running, unless the request was restored.
  ToolApprovalRequest? pendingForRunningCall({
    required String toolCallId,
    required String toolName,
    required String? conversationId,
    required bool loading,
    bool messageStreaming = false,
  }) {
    if (!loading) return null;
    final request = pendingFor(
      toolCallId: toolCallId,
      conversationId: conversationId,
    );
    if (request == null || request.toolName != toolName) return null;
    return toolName != LocalToolNames.appControl ||
            messageStreaming ||
            request.restored
        ? request
        : null;
  }

  /// Look up a pending request by conversation and tool-call id.
  ///
  /// Prefers an exact `(conversationId, toolCallId)` match. If none exists, an
  /// unscoped request (`conversationId == null`) with the same [toolCallId] is
  /// returned as a fail-safe. Another conversation's request is never returned.
  ToolApprovalRequest? pendingFor({
    required String toolCallId,
    String? conversationId,
  }) {
    if (toolCallId.isEmpty) return null;
    final scopedId = conversationId?.trim() ?? '';
    if (scopedId.isNotEmpty) {
      final scoped = _pending[_scopedKey(scopedId, toolCallId)];
      if (scoped != null) return scoped;
      return _findUnscoped(toolCallId);
    }
    final matches = _pending.values
        .where((req) => req.toolCallId == toolCallId)
        .toList();
    if (matches.length == 1) return matches.single;
    return _findUnscoped(toolCallId);
  }

  /// Request approval for a tool call.
  /// Returns a [Future] that completes when the user approves or denies.
  ///
  /// New requests should pass [conversationId]. A null conversation is stored
  /// under a unique unscoped key so two chats cannot overwrite each other.
  Future<ToolApprovalResult> requestApproval({
    required String toolCallId,
    required String toolName,
    bool allowFullAccess = true,
    required Map<String, dynamic> arguments,
    String? conversationId,
    String? workspaceId,
    String? assistantId,
    String? requestedPath,
    String? realTarget,
  }) {
    final key = _storageKey(conversationId, toolCallId);
    final existing = _pending[key];
    if (existing != null && !existing.restored) {
      if (!allowFullAccess || !existing.allowFullAccess) {
        return Future.value(ToolApprovalResult.denied('call_id_conflict'));
      }
      return existing.future;
    }
    final completer = Completer<ToolApprovalResult>();
    final request = ToolApprovalRequest(
      toolCallId: toolCallId,
      toolName: toolName,
      allowFullAccess: allowFullAccess,
      arguments: arguments,
      conversationId: _storedConversationId(conversationId),
      workspaceId: workspaceId,
      assistantId: assistantId,
      requestedPath: requestedPath,
      realTarget: realTarget,
      completer: completer,
    );
    final answered = _answered.remove(key);
    if (answered != null && answered.$1._asksTheSameAs(request)) {
      return Future.value(answered.$2);
    }
    // A later turn may reuse the ID of a call that was never answered.
    existing?._completer.complete(ToolApprovalResult.denied('cancelled'));
    _pending[key] = request;
    notifyListeners();
    return completer.future;
  }

  /// Asks again for a call that still waited when the app closed. [saved] is
  /// its [ToolApprovalRequest.toJson]. Returns null if the call already waits.
  ToolApprovalRequest? restore(
    Map<String, dynamic> saved, {
    required String toolCallId,
    required String toolName,
    required String conversationId,
  }) {
    final key = _scopedKey(conversationId, toolCallId);
    if (_pending.containsKey(key)) return null;
    final request = _pending[key] = ToolApprovalRequest(
      toolCallId: toolCallId,
      toolName: toolName,
      allowFullAccess: saved['allowFullAccess'] == true,
      arguments: (saved['arguments'] as Map).cast<String, dynamic>(),
      conversationId: conversationId,
      workspaceId: saved['workspaceId'] as String?,
      assistantId: saved['assistantId'] as String?,
      requestedPath: saved['requestedPath'] as String?,
      realTarget: saved['realTarget'] as String?,
      restored: true,
      completer: Completer<ToolApprovalResult>(),
    );
    notifyListeners();
    return request;
  }

  /// Runs [action] with the user's answer to a [restore]d request. The answer
  /// serves one identical request; anything else asks the user again.
  Future<T> withAnswer<T>(
    ToolApprovalRequest request,
    ToolApprovalResult result,
    Future<T> Function() action,
  ) async {
    final key = _scopedKey(request.conversationId!, request.toolCallId);
    _answered[key] = (request, result);
    try {
      return await action();
    } finally {
      _answered.remove(key);
    }
  }

  /// Approve a pending tool call.
  void approve(String toolCallId, {String? conversationId}) {
    final req = _takePending(
      toolCallId: toolCallId,
      conversationId: conversationId,
    );
    if (req != null && !req._completer.isCompleted) {
      req._completer.complete(ToolApprovalResult.approved());
    }
    notifyListeners();
  }

  /// Release only this conversation's ordinary approvals after persisting its grant.
  void approveConversationTools({
    required String conversationId,
    String? workspaceId,
    String? assistantId,
  }) {
    if (conversationId.isEmpty) return;
    final matches = _pending.entries
        .where((e) => e.value.conversationId == conversationId)
        .toList();
    for (final entry in matches) {
      final req = entry.value;
      final stale =
          (req.workspaceId != null && req.workspaceId != workspaceId) ||
          (req.assistantId != null && req.assistantId != assistantId);
      if (!stale && !req.allowFullAccess) continue;
      _pending.remove(entry.key);
      if (!req._completer.isCompleted) {
        req._completer.complete(
          stale
              ? ToolApprovalResult.denied('context_changed')
              : ToolApprovalResult.approved(byFullAccess: true),
        );
      }
    }
    notifyListeners();
  }

  /// Deny a pending tool call with an optional reason.
  void deny(String toolCallId, {String? reason, String? conversationId}) {
    final req = _takePending(
      toolCallId: toolCallId,
      conversationId: conversationId,
    );
    if (req != null && !req._completer.isCompleted) {
      req._completer.complete(ToolApprovalResult.denied(reason));
    }
    notifyListeners();
  }

  /// Cancel all pending approvals (e.g., when streaming is cancelled).
  void cancelAll() {
    for (final req in _pending.values) {
      if (!req._completer.isCompleted) {
        req._completer.complete(ToolApprovalResult.denied('cancelled'));
      }
    }
    _pending.clear();
    notifyListeners();
  }

  /// Cancel pending approvals that belong to [conversationId]. Requests with
  /// no recorded conversation are cancelled too (fail-safe against leaking a
  /// blocked tool handler), but approvals owned by other conversations keep
  /// waiting so cancelling one conversation cannot break another's stream.
  /// Restored requests belong to an earlier reply and keep waiting too.
  void cancelForConversation(String conversationId) {
    final toCancel = _pending.values
        .where(
          (req) =>
              !req.restored &&
              (req.conversationId == null ||
                  req.conversationId == conversationId),
        )
        .toList();
    if (toCancel.isEmpty) return;
    for (final req in toCancel) {
      _pending.removeWhere((_, value) => identical(value, req));
      if (!req._completer.isCompleted) {
        req._completer.complete(ToolApprovalResult.denied('cancelled'));
      }
    }
    notifyListeners();
  }

  ToolApprovalRequest? _takePending({
    required String toolCallId,
    String? conversationId,
  }) {
    final scopedId = conversationId?.trim() ?? '';
    if (scopedId.isNotEmpty) {
      final scoped = _pending.remove(_scopedKey(scopedId, toolCallId));
      if (scoped != null) return scoped;
      return _removeUnscoped(toolCallId);
    }
    final matches = _pending.entries
        .where((entry) => entry.value.toolCallId == toolCallId)
        .toList();
    if (matches.length == 1) {
      _pending.remove(matches.single.key);
      return matches.single.value;
    }
    return _removeUnscoped(toolCallId);
  }

  ToolApprovalRequest? _findUnscoped(String toolCallId) {
    final matches = _pending.values
        .where(
          (req) =>
              req.toolCallId == toolCallId &&
              (req.conversationId == null || req.conversationId!.isEmpty),
        )
        .toList();
    if (matches.length == 1) return matches.single;
    return null;
  }

  ToolApprovalRequest? _removeUnscoped(String toolCallId) {
    final matches = _pending.entries
        .where(
          (entry) =>
              entry.value.toolCallId == toolCallId &&
              (entry.value.conversationId == null ||
                  entry.value.conversationId!.isEmpty),
        )
        .toList();
    if (matches.length != 1) return null;
    _pending.remove(matches.single.key);
    return matches.single.value;
  }

  _PendingKey _storageKey(String? conversationId, String toolCallId) {
    final scopedId = conversationId?.trim() ?? '';
    if (scopedId.isNotEmpty) {
      return _scopedKey(scopedId, toolCallId);
    }
    return (scope: 'unscoped:${_unscopedSeq++}', toolCallId: toolCallId);
  }

  static _PendingKey _scopedKey(String conversationId, String toolCallId) {
    return (scope: conversationId, toolCallId: toolCallId);
  }

  static String? _storedConversationId(String? conversationId) {
    final trimmed = conversationId?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
