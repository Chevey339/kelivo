import 'subagent/delegation.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';

import '../models/tool_permission_mode.dart';
import '../models/workspace_binding.dart';
import 'chat/chat_service.dart';
import 'api/tool_call_cancellation.dart';
import '../../features/home/services/tool_approval_service.dart';

class ToolPermissionException implements Exception {
  const ToolPermissionException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => '$code: $message';
}

/// Device-local grants belong to a conversation, never the foreground page.
class ConversationToolPermissions {
  ConversationToolPermissions._(this.chat);
  static final _instances = Expando<ConversationToolPermissions>();
  factory ConversationToolPermissions.forChat(ChatService chat) =>
      _instances[chat] ??= ConversationToolPermissions._(chat);
  final ChatService chat;
  final _tails = <String, Future<void>>{};
  final _revisions = <String, int>{};
  final _requestedModes = <String, ToolPermissionMode>{};

  ToolPermissionState? read(String id) {
    final child = chat.getConversation(id);
    final parentId = child?.subagent?['parent'];
    if (parentId is String) {
      final parent = chat.getConversation(parentId);
      if (parent == null ||
          parent.subagent != null ||
          child!.subagent?['parentAssistant'] != parent.assistantId) {
        return null;
      }
      final binding = WorkspaceBinding.fromExtras(child.extras);
      final root = read(parentId);
      if (root == null || root.workspaceId != binding.workspaceId) return null;
      return ToolPermissionState(
        mode: root.mode,
        workspaceId: root.workspaceId,
        assistantId: child.assistantId,
      );
    }
    final saved = _readStored(id);
    if (saved == null ||
        _requestedModes[id] != ToolPermissionMode.requestApproval) {
      return saved;
    }
    // A queued revocation must also fence new calls while an older enable save
    // is completing. Failed saves remove this fence and retain the stored mode.
    return ToolPermissionState(
      mode: ToolPermissionMode.requestApproval,
      workspaceId: saved.workspaceId,
      assistantId: saved.assistantId,
    );
  }

  ToolPermissionState? _readStored(String id) {
    final conversation = chat.getConversation(id);
    if (conversation == null) return null;
    return ToolPermissionState(
      mode: ToolPermissionMode.fromExtras(conversation.extras),
      workspaceId: WorkspaceBinding.fromExtras(conversation.extras).workspaceId,
      assistantId: conversation.assistantId,
    );
  }

  Future<void> setMode(
    String id,
    ToolPermissionMode mode, {
    ToolApprovalService? approvals,
  }) {
    final expected = read(id);
    if (expected == null) {
      return Future.error(
        const ToolPermissionException(
          'context_changed',
          'Conversation no longer exists',
        ),
      );
    }
    final parent = chat.getConversation(id)?.subagent?['parent'];
    if (parent is String) return setMode(parent, mode, approvals: approvals);
    final revision = (_revisions[id] ?? 0) + 1;
    final expectedOwner = chat.getConversation(id)?.copyWith();
    _revisions[id] = revision;
    _requestedModes[id] = mode;
    final previous = _tails[id] ?? Future<void>.value();
    final result = previous.then((_) async {
      final current = read(id);
      if (current == null ||
          current.workspaceId != expected.workspaceId ||
          current.assistantId != expected.assistantId) {
        throw const ToolPermissionException(
          'context_changed',
          'Conversation context changed',
        );
      }
      await chat.updateConversationExtras(id, (extras) {
        final owner = _readStored(id);
        if (owner == null ||
            owner.assistantId != expected.assistantId ||
            WorkspaceBinding.fromExtras(extras).workspaceId !=
                expected.workspaceId) {
          throw const ToolPermissionException(
            'context_changed',
            'Conversation context changed',
          );
        }
        return mode.applyTo(extras);
      }, expectedOwner: expectedOwner);
      final saved = _readStored(id);
      if (saved == null ||
          saved.mode != mode ||
          saved.workspaceId != expected.workspaceId ||
          saved.assistantId != expected.assistantId) {
        throw const ToolPermissionException(
          'context_changed',
          'Permission was not saved',
        );
      }
      if (_revisions[id] == revision && mode == ToolPermissionMode.fullAccess) {
        for (final child in chat.subtasksFor(id)) {
          if (read(child.id)?.mode == ToolPermissionMode.fullAccess) {
            approvals?.approveConversationTools(
              conversationId: child.id,
              workspaceId: saved.workspaceId,
              assistantId: child.assistantId,
            );
          }
        }
        approvals?.approveConversationTools(
          conversationId: id,
          workspaceId: saved.workspaceId,
          assistantId: saved.assistantId,
        );
      }
    });
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace __) {},
    );
    _tails[id] = tail;
    unawaited(
      tail.then((_) {
        if (identical(_tails[id], tail)) {
          _tails.remove(id);
          _revisions.remove(id);
          _requestedModes.remove(id);
        }
      }),
    );
    return result;
  }
}

/// Lives for one tool call. A manual approval never authorizes another call.
class ToolCallPermission {
  ToolCallPermission({
    required this.toolName,
    required this.toolCallId,
    required this.readState,
    this.conversationId,
    this.workspaceId,
    this.assistantId,
    this.approvals,
    this.stateChanges,
    this.isEnabled,
  });
  final String toolName;
  final String toolCallId;
  final String? conversationId;
  final String? workspaceId;
  final String? assistantId;
  final ToolPermissionState? Function() readState;
  final ToolApprovalService? approvals;
  final Listenable? stateChanges;
  final bool Function()? isEnabled;
  bool _approvedOnce = false;
  bool byFullAccess = false;

  ToolPermissionState check() {
    ToolCallCancellation.current?.throwIfCancelled();
    if (isEnabled?.call() == false) {
      throw const ToolPermissionException(
        'tool_disabled',
        'This tool is disabled',
      );
    }
    final state = readState();
    if (state == null ||
        (workspaceId != null && state.workspaceId != workspaceId) ||
        (conversationId != null && state.assistantId != assistantId)) {
      throw const ToolPermissionException(
        'context_changed',
        'Conversation context changed',
      );
    }
    return state;
  }

  /// Revalidate the grant immediately before dispatch after an asynchronous wait.
  void checkAuthorized() {
    final state = check();
    if (byFullAccess && state.mode != ToolPermissionMode.fullAccess) {
      byFullAccess = false;
      throw const ToolPermissionException(
        'approval_denied',
        'Full access was revoked',
      );
    }
  }

  Future<void> authorize({
    required bool needed,
    bool allowFullAccess = true,
    required Map<String, dynamic> arguments,
    String? requestedPath,
    String? realTarget,
    void Function()? validateScope,
  }) async {
    var state = check();
    validateScope?.call();
    if (!needed || _approvedOnce) return;
    if (allowFullAccess && state.mode == ToolPermissionMode.fullAccess) {
      byFullAccess = true;
      return;
    }
    byFullAccess = false;
    if (approvals == null) {
      throw const ToolPermissionException(
        'approval_denied',
        'Approval is unavailable',
      );
    }
    final requestId = toolCallId.isEmpty
        ? '${toolName}_${DateTime.now().microsecondsSinceEpoch}'
        : toolCallId;
    void invalidate() {
      if (ToolCallCancellation.current?.isCancelled() == true) return;
      try {
        check();
        validateScope?.call();
      } on ToolPermissionException catch (error) {
        approvals!.deny(
          requestId,
          conversationId: conversationId,
          reason: error.code,
        );
      }
    }

    stateChanges?.addListener(invalidate);
    void Function()? removeCancellation;
    late final ToolApprovalResult result;
    try {
      final pending = approvals!.requestApproval(
        toolCallId: requestId,
        allowFullAccess: allowFullAccess,
        toolName: toolName,
        arguments: arguments,
        conversationId: conversationId,
        workspaceId: workspaceId,
        assistantId: assistantId,
        requestedPath: requestedPath,
        realTarget: realTarget,
      );
      void cancel() => approvals!.deny(
        requestId,
        conversationId: conversationId,
        reason: 'cancelled',
      );
      removeCancellation = ToolCallCancellation.current?.onCancel(cancel);
      result =
          await (ToolApprovalWait.current?.waitForApproval(
                pending,
                cancel,
                (r) => r.approved,
              ) ??
              pending);
    } finally {
      removeCancellation?.call();
      stateChanges?.removeListener(invalidate);
    }
    state = check();
    validateScope?.call();
    if (!result.approved || (!allowFullAccess && result.byFullAccess)) {
      throw ToolPermissionException(
        result.denyReason == 'context_changed'
            ? 'context_changed'
            : 'approval_denied',
        result.denyReason ?? 'User denied the tool call',
      );
    }
    if (result.byFullAccess) {
      // A grant may have been revoked while a released call was resuming.
      if (state.mode != ToolPermissionMode.fullAccess) {
        return authorize(
          needed: needed,
          arguments: arguments,
          requestedPath: requestedPath,
          realTarget: realTarget,
          validateScope: validateScope,
        );
      }
      byFullAccess = true;
    } else {
      _approvedOnce = true;
      byFullAccess = false;
    }
  }
}
