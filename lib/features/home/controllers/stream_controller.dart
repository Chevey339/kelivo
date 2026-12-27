import '../../../core/services/api/request_tool_declarations.dart';
import '../../../core/services/subagent/delegation.dart';
import '../../../core/services/api/request_image_context.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import '../../../core/models/chat_message.dart';
import '../../../core/models/message_part.dart';
import '../../../core/models/token_usage.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/services/api/chat_api_service.dart';
import '../../../core/services/api/stream/stream_chunk.dart';
import '../../../core/services/api/stream/stream_chunk_handler.dart';
import 'assistant_part_snapshots.dart';
import '../../../core/services/api/stream/stream_text_buffer.dart';
import '../../../core/services/workspace/workspace_tool_preview.dart';
import '../../chat/widgets/chat_message_widget.dart';
import '../../chat/utils/tool_event_deduplication.dart';
import '../../../utils/markdown_media_sanitizer.dart';
import 'streaming_content_notifier.dart';

export 'streaming_content_notifier.dart';

/// Controller for managing streaming message generation.
///
/// This controller handles:
/// - Stream chunk processing (content, reasoning, tool calls, tool results)
/// - Stream throttling to reduce UI rebuild frequency
/// - Reasoning state management (including segments)
/// - Tool UI state management
/// - Inline image sanitization during streaming
///
/// The controller is designed to work alongside ChatController and be used
/// by the home page to handle streaming generation without cluttering the UI code.
class StreamController {
  StreamController({
    required this.onStateChanged,
    required this.getSettingsProvider,
    required this.getCurrentConversationId,
    this.onStreamTick,
    this.onMessagePresented,
  });

  /// Callback when state changes (trigger setState in the widget).
  /// NOTE: This should only be used for non-streaming state changes.
  /// For streaming content updates, use streamingContentNotifier instead.
  final VoidCallback onStateChanged;

  /// Optional callback fired during streaming updates (e.g., auto-scroll).
  final VoidCallback? onStreamTick;
  final ValueChanged<String>? onMessagePresented;

  /// Lightweight notifier for streaming content updates.
  /// This avoids triggering full page rebuilds during streaming.
  final StreamingContentNotifier streamingContentNotifier =
      StreamingContentNotifier();

  /// Set of message IDs currently being streamed.
  /// Used to suppress onStateChanged calls during streaming.
  final Set<String> _activeStreamingIds = <String>{};

  /// Check if any message is currently streaming.
  bool get isAnyMessageStreaming => _activeStreamingIds.isNotEmpty;

  /// Mark a message as actively streaming.
  /// Also creates the StreamingContentNotifier for this message so that
  /// MessageListView can detect it and use ValueListenableBuilder.
  void markStreamingStarted(String messageId) {
    _activeStreamingIds.add(messageId);
    // Pre-create notifier so MessageListView can detect streaming state
    streamingContentNotifier.getNotifier(messageId);
  }

  /// Mark a message as no longer streaming.
  void markStreamingEnded(String messageId) {
    _activeStreamingIds.remove(messageId);
  }

  /// Call onStateChanged only if no messages are actively streaming.
  /// During streaming, UI updates are handled by ValueListenableBuilder.
  void _safeNotifyStateChanged() {
    if (_activeStreamingIds.isEmpty) {
      onStateChanged();
    }
  }

  /// Get current settings provider (for auto-collapse setting, etc.).
  final SettingsProvider Function() getSettingsProvider;

  /// Get current conversation ID (for checking if we should update UI).
  final String? Function() getCurrentConversationId;

  // ============================================================================
  // State Maps
  // ============================================================================

  /// Reasoning data per assistant message.
  final Map<String, ReasoningData> _reasoning = <String, ReasoningData>{};
  Map<String, ReasoningData> get reasoning => _reasoning;

  /// Reasoning segments per assistant message (for interleaved tool/thinking).
  final Map<String, List<ReasoningSegmentData>> _reasoningSegments =
      <String, List<ReasoningSegmentData>>{};
  Map<String, List<ReasoningSegmentData>> get reasoningSegments =>
      _reasoningSegments;

  /// Content/text split metadata per assistant message.
  final Map<String, ContentSplitData> _contentSplits =
      <String, ContentSplitData>{};
  Map<String, ContentSplitData> get contentSplits => _contentSplits;

  /// Tool UI parts per assistant message.
  final Map<String, List<ToolUIPart>> _toolParts = <String, List<ToolUIPart>>{};
  Map<String, List<ToolUIPart>> get toolParts => _toolParts;

  /// Vendor reasoning details (OpenRouter-style `reasoning_details`, may carry
  /// thinking signatures) per assistant message. Persisted inside the
  /// reasoningSegmentsJson payload so they can be echoed back on later turns.
  final Map<String, dynamic> _reasoningDetails = <String, dynamic>{};
  Map<String, dynamic> get reasoningDetails => _reasoningDetails;

  /// Decoded reasoningSegmentsJson payloads memoized per message so repeated
  /// restores share a single JSON decode.
  final Map<String, _DecodedReasoningPayload> _decodedReasoningPayloads =
      <String, _DecodedReasoningPayload>{};

  /// Assistant message IDs whose persisted UI state has already been restored;
  /// repeat restores (e.g. paging re-walks the whole window) skip them until
  /// their state is cleared.
  final Set<String> _restoredUiMessageIds = <String>{};
  final Map<String, ({bool? reasoning, List<bool> segments})>
  _offWindowExpansion = {};

  int _reasoningPayloadDecodeCount = 0;

  /// Number of reasoningSegmentsJson payload decodes actually performed.
  @visibleForTesting
  int get reasoningPayloadDecodeCount => _reasoningPayloadDecodeCount;

  /// Store the latest reasoning details snapshot for a message.
  void setReasoningDetails(String messageId, dynamic details) {
    if (details == null) return;
    _reasoningDetails[messageId] = details;
  }

  // ============================================================================
  // Throttle State
  // ============================================================================

  /// UI output interval for streaming content.
  static const Duration _streamThrottleInterval = Duration(milliseconds: 50);
  static const int _streamSmoothMinCount = 2;
  static const int _streamSmoothBaseCount = 40;
  static const int _streamSmoothMaxCount = 240;
  static const double _streamSmoothPickRate = 0.1;
  static const int _streamSmoothMoveAverageLength = 10;

  /// Throttle timers per message ID.
  final Map<String, Timer?> _streamThrottleTimers = <String, Timer?>{};

  /// Per-message smooth output state.
  final Map<String, _StreamSmoothState> _streamSmoothStates =
      <String, _StreamSmoothState>{};
  bool _presentationEnabled = true;
  final _subtaskViews = <Object, String>{};

  bool _isPresented(String conversationId) =>
      (_presentationEnabled && getCurrentConversationId() == conversationId) ||
      _subtaskViews.containsValue(conversationId);

  /// A visible transcript can stream alongside the main chat on desktop or
  /// in place of the covered home route on mobile.
  void setSubtaskView(Object view, String? conversationId) {
    if (_subtaskViews[view] == conversationId) return;
    if (conversationId == null) {
      _subtaskViews.remove(view);
    } else {
      _subtaskViews[view] = conversationId;
    }
    refreshPresentation();
  }

  /// Pause presentation while the home route/app is hidden; ingestion continues.
  void setPresentationEnabled(bool enabled) {
    _presentationEnabled = enabled;
    refreshPresentation();
  }

  /// Re-arm pending output when returning to a conversation, even during a
  /// provider pause with no new deltas to wake its presentation timer.
  void refreshPresentation() {
    for (final entry in _streamSmoothStates.entries) {
      if (_isPresented(entry.value.conversationId)) {
        _ensureStreamTimer(entry.key);
      } else {
        _streamThrottleTimers.remove(entry.key)?.cancel();
        if (entry.value.hasPendingPresentation) {
          entry.value.catchUpOnShow = true;
        }
      }
    }
  }

  /// Delay before sanitizing inline base64 images.
  static const Duration _inlineImageSanitizeDelay = Duration(milliseconds: 120);

  /// Timers for inline image sanitization per message.
  final Map<String, Timer?> _inlineImageSanitizeTimers = <String, Timer?>{};

  /// Set of message IDs currently being sanitized.
  final Set<String> _inlineImageSanitizing = <String>{};

  // ============================================================================
  // Public Methods - State Access
  // ============================================================================

  /// Get reasoning data for a message.
  ReasoningData? getReasoningData(String messageId) => _reasoning[messageId];

  /// Set reasoning data for a message.
  void setReasoningData(String messageId, ReasoningData data) {
    _reasoning[messageId] = data;
  }

  /// Remove reasoning data for a message.
  void removeReasoningData(String messageId) {
    _reasoning.remove(messageId);
  }

  /// Get reasoning segments for a message.
  List<ReasoningSegmentData>? getReasoningSegments(String messageId) =>
      _reasoningSegments[messageId];

  /// Set reasoning segments for a message.
  void setReasoningSegments(
    String messageId,
    List<ReasoningSegmentData> segments,
  ) {
    _reasoningSegments[messageId] = segments;
  }

  /// Remove reasoning segments for a message.
  void removeReasoningSegments(String messageId) {
    _reasoningSegments.remove(messageId);
  }

  /// Get content split metadata for a message.
  ContentSplitData? getContentSplitData(String messageId) =>
      _contentSplits[messageId];

  /// Set content split metadata for a message.
  void setContentSplitData(String messageId, ContentSplitData data) {
    _contentSplits[messageId] = data;
  }

  /// Remove content split metadata for a message.
  void removeContentSplitData(String messageId) {
    _contentSplits.remove(messageId);
  }

  int getReasoningSegmentCount(String messageId) =>
      _reasoningSegments[messageId]?.length ?? 0;

  int getToolPartsCount(String messageId) => _toolParts[messageId]?.length ?? 0;

  /// Get tool parts for a message.
  List<ToolUIPart>? getToolParts(String messageId) => _toolParts[messageId];

  ToolUIPart? lastLoadingTool(String messageId) {
    final parts = _toolParts[messageId];
    return parts is ToolPartSnapshot
        ? parts.lastLoading
        : parts?.reversed.where((part) => part.loading).firstOrNull;
  }

  /// Set tool parts for a message.
  void setToolParts(String messageId, List<ToolUIPart> parts) {
    _toolParts[messageId] = ToolPartSnapshot(parts);
  }

  /// Remove tool parts for a message.
  void removeToolParts(String messageId) {
    _toolParts.remove(messageId);
  }

  /// Clear all state for a message (reasoning, segments, tools).
  void clearMessageState(String messageId) {
    _offWindowExpansion.remove(messageId);
    _reasoning.remove(messageId);
    _reasoningSegments.remove(messageId);
    _contentSplits.remove(messageId);
    _toolParts.remove(messageId);
    _reasoningDetails.remove(messageId);
    _decodedReasoningPayloads.remove(messageId);
    _restoredUiMessageIds.remove(messageId);
    _cleanupStreamTimers(messageId);
  }

  /// Clear cached UI state while preserving any runs still owned by ChatActions.
  void clearAllState({Set<String> keepMessageIds = const {}}) {
    bool discard(String id) => !keepMessageIds.contains(id);
    _offWindowExpansion.removeWhere((id, _) => discard(id));
    _reasoning.removeWhere((id, _) => discard(id));
    _reasoningSegments.removeWhere((id, _) => discard(id));
    _contentSplits.removeWhere((id, _) => discard(id));
    _toolParts.removeWhere((id, _) => discard(id));
    _reasoningDetails.removeWhere((id, _) => discard(id));
    _decodedReasoningPayloads.removeWhere((id, _) => discard(id));
    _restoredUiMessageIds.removeWhere(discard);
    _cancelAllTimers(keepMessageIds: keepMessageIds);
    streamingContentNotifier.clear(keepMessageIds: keepMessageIds);
  }

  /// Release decoded history payloads while remembering the user's small
  /// expand/collapse choices. Background generation remains owned by its run.
  void pruneOffWindowState(Set<String> visibleMessageIds) {
    final retained = {...visibleMessageIds, ..._activeStreamingIds};
    final ids = {
      ..._reasoning.keys,
      ..._reasoningSegments.keys,
      ..._contentSplits.keys,
      ..._toolParts.keys,
      ..._reasoningDetails.keys,
      ..._decodedReasoningPayloads.keys,
      ..._restoredUiMessageIds,
    };
    for (final id in ids) {
      if (retained.contains(id)) continue;
      final reasoning = _reasoning[id]?.expanded;
      final segments = [
        for (final segment
            in _reasoningSegments[id] ?? const <ReasoningSegmentData>[])
          segment.expanded,
      ];
      clearMessageState(id);
      if (reasoning != null || segments.isNotEmpty) {
        _offWindowExpansion[id] = (reasoning: reasoning, segments: segments);
      }
    }
  }

  /// Re-apply in-bubble retry UI after [clearAllState] / conversation switch.
  ///
  /// [RetryStatus] on a still-alive [StreamingState] is the source of truth;
  /// it can rebuild a notifier that was explicitly cleared.
  /// Finished messages must not be re-marked streaming.
  void restoreRetryStatus(String messageId, RetryStatus? status) {
    if (status == null) return;
    if (!_activeStreamingIds.contains(messageId)) return;
    streamingContentNotifier.updateRetryStatus(messageId, status);
  }

  // ============================================================================
  // Reasoning Serialization
  // ============================================================================

  /// Serialize reasoning segments to JSON string.
  String serializeReasoningSegments(List<ReasoningSegmentData> segments) {
    final list = segments
        .map(
          (s) => {
            'text': s.text,
            'startAt': s.startAt?.toIso8601String(),
            'finishedAt': s.finishedAt?.toIso8601String(),
            'expanded': s.expanded,
            'toolStartIndex': s.toolStartIndex,
          },
        )
        .toList();
    return _encodeJson(list);
  }

  String serializeReasoningSegmentsWithSplits(
    List<ReasoningSegmentData> segments, {
    List<int>? contentSplitOffsets,
    List<int>? reasoningCountAtSplit,
    List<int>? toolCountAtSplit,
    dynamic reasoningDetails,
  }) {
    final list = segments
        .map(
          (s) => {
            'text': s.text,
            'startAt': s.startAt?.toIso8601String(),
            'finishedAt': s.finishedAt?.toIso8601String(),
            'expanded': s.expanded,
            'toolStartIndex': s.toolStartIndex,
          },
        )
        .toList();

    final splits = validateContentSplits(
      contentSplitOffsets,
      reasoningCountAtSplit,
      toolCountAtSplit,
    );

    if (splits == null && reasoningDetails == null) {
      return _encodeJson(list);
    }

    return _encodeJson({
      'v': 2,
      'segments': list,
      if (splits != null) 'contentSplits': splits.toJson(),
      if (reasoningDetails != null) 'reasoningDetails': reasoningDetails,
    });
  }

  /// Extract persisted vendor reasoning details (if any) from a serialized
  /// reasoningSegmentsJson payload.
  dynamic deserializeReasoningDetails(String? json) {
    return _DecodedReasoningPayload.decode(json).reasoningDetails;
  }

  /// Deserialize reasoning segments from JSON string.
  List<ReasoningSegmentData> deserializeReasoningSegments(String? json) {
    return _DecodedReasoningPayload.decode(json).segments;
  }

  ContentSplitData? deserializeContentSplits(String? json) {
    return _DecodedReasoningPayload.decode(json).contentSplits;
  }

  // Simple JSON encode/decode to avoid importing dart:convert in this file
  String _encodeJson(dynamic obj) {
    return _jsonEncode(obj);
  }

  // ============================================================================
  // Tool Parts Deduplication
  // ============================================================================

  /// Deduplicate tool UI parts by id or by name+args when id is empty.
  List<ToolUIPart> dedupeToolPartsList(List<ToolUIPart> parts) {
    final completedIds = <String>{
      for (final p in parts)
        if (p.id.trim().isNotEmpty && hasCompletedToolContent(p.content))
          p.id.trim(),
    };
    final completedNoIdBases = <String>{
      for (final p in parts)
        if (p.id.trim().isEmpty && hasCompletedToolContent(p.content))
          toolEventBaseKey(p.toolName, p.arguments),
    };
    final indexByKey = <String, int>{};
    final out = <ToolUIPart>[];
    for (final p in parts) {
      final id = p.id.trim();
      if (!hasCompletedToolContent(p.content) &&
          ((id.isNotEmpty && completedIds.contains(id)) ||
              (id.isEmpty &&
                  completedNoIdBases.contains(
                    toolEventBaseKey(p.toolName, p.arguments),
                  )))) {
        continue;
      }
      final key = toolEventIdentityKey(
        id: p.id,
        name: p.toolName,
        arguments: p.arguments,
        content: p.content,
      );
      final existingIndex = indexByKey[key];
      if (existingIndex != null) {
        if (id.isNotEmpty) out[existingIndex] = p;
        continue;
      }
      indexByKey[key] = out.length;
      out.add(p);
    }
    return out;
  }

  // ============================================================================
  // Stream Throttling
  // ============================================================================

  /// Schedule a throttled UI update for streaming content.
  ///
  /// This method uses StreamingContentNotifier to update only the streaming
  /// message widget, avoiding full page rebuilds that cause lag.
  void scheduleThrottledUpdate(
    String messageId,
    String conversationId,
    String Function() contentBuilder, {
    List<MessagePart> Function(String visibleText)? partsBuilder,
    required void Function(String messageId, String content, int totalTokens)
    updateMessageInList,
    required int totalTokens,
    List<int>? contentSplitOffsets,
    List<int>? reasoningCountAtSplit,
    List<int>? toolCountAtSplit,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? durationMs,
  }) {
    final state = _streamSmoothStates.putIfAbsent(
      messageId,
      _StreamSmoothState.new,
    );
    state
      ..conversationId = conversationId
      ..contentBuilder = contentBuilder
      ..contentDirty = true
      ..partsBuilder = partsBuilder
      ..totalTokens = totalTokens
      ..contentSplitOffsets = contentSplitOffsets
      ..reasoningCountAtSplit = reasoningCountAtSplit
      ..toolCountAtSplit = toolCountAtSplit
      ..promptTokens = promptTokens
      ..completionTokens = completionTokens
      ..cachedTokens = cachedTokens
      ..durationMs = durationMs
      ..updateMessageInList = updateMessageInList;

    // Ensure notifier exists for this message
    streamingContentNotifier.getNotifier(messageId);

    _ensureStreamTimer(messageId);
  }

  void _ensureStreamTimer(String messageId) {
    final state = _streamSmoothStates[messageId];
    if (state == null || !state.hasPendingPresentation) return;
    if (!_isPresented(state.conversationId)) {
      state.catchUpOnShow = true;
      return;
    }
    _streamThrottleTimers[messageId] ??= Timer(_streamThrottleInterval, () {
      _streamThrottleTimers.remove(messageId);
      _flushSmoothStreamTick(messageId);
    });
  }

  void schedulePartsUpdate(
    String messageId,
    String conversationId, {
    required String Function() contentBuilder,
    required List<MessagePart> Function(String) partsBuilder,
    required int totalTokens,
  }) {
    final state = _streamSmoothStates.putIfAbsent(
      messageId,
      _StreamSmoothState.new,
    );
    state
      ..conversationId = conversationId
      ..contentBuilder = contentBuilder
      ..contentDirty = true
      ..partsBuilder = partsBuilder
      ..partsDirty = true
      ..totalTokens = totalTokens;
    _ensureStreamTimer(messageId);
  }

  void _applyContentBuilder(_StreamSmoothState state) {
    final builder = state.contentBuilder;
    if (builder == null || !state.contentDirty) return;
    state.contentDirty = false;
    state.targetContent = builder();
  }

  void _flushSmoothStreamTick(String messageId) {
    final state = _streamSmoothStates[messageId];
    if (state == null) return;
    if (!_isPresented(state.conversationId)) return;

    if (state.toolsDirty) {
      state.toolsDirty = false;
      state.heightDirty = false;
      streamingContentNotifier.notifyToolPartsUpdated(
        messageId,
        contentSplitOffsets: state.contentSplitOffsets,
        reasoningCountAtSplit: state.reasoningCountAtSplit,
        toolCountAtSplit: state.toolCountAtSplit,
      );
    } else if (state.heightDirty) {
      state.heightDirty = false;
      streamingContentNotifier.notifyToolHeightChanged(messageId);
    }
    _applyContentBuilder(state);
    // Deltas received offscreen are already history when the user returns.
    // Publish that prefix once. Subsequent live deltas use the normal typewriter.
    final nextContent = state.catchUpOnShow
        ? state.flushTargetContent()
        : state.takeNextContentSlice(
            minCount: _streamSmoothMinCount,
            baseCount: _streamSmoothBaseCount,
            maxCount: _streamSmoothMaxCount,
            pickRate: _streamSmoothPickRate,
            moveAverageLength: _streamSmoothMoveAverageLength,
          );
    state.catchUpOnShow = false;
    if (nextContent != null || state.reasoningDirty || state.partsDirty) {
      _publishSmoothStreamContent(
        messageId,
        state,
        nextContent ?? state.visibleContent,
      );
    }
    _ensureStreamTimer(messageId);
  }

  void _publishSmoothStreamContent(
    String messageId,
    _StreamSmoothState state,
    String content,
  ) {
    streamingContentNotifier.updateContent(
      messageId,
      content,
      state.totalTokens,
      parts: state.partsBuilder?.call(content),
      reasoningText: state.reasoningDirty ? state.pendingReasoning?.text : null,
      reasoningStartAt: state.pendingReasoningStartAt,
      forceRebuild: state.reasoningActivityDirty,
      contentSplitOffsets: state.contentSplitOffsets,
      reasoningCountAtSplit: state.reasoningCountAtSplit,
      toolCountAtSplit: state.toolCountAtSplit,
      promptTokens: state.promptTokens,
      completionTokens: state.completionTokens,
      cachedTokens: state.cachedTokens,
      durationMs: state.durationMs,
    );
    state.reasoningDirty = false;
    state.reasoningActivityDirty = false;
    state.partsDirty = false;
    if (_presentationEnabled &&
        getCurrentConversationId() == state.conversationId) {
      state.updateMessageInList?.call(
        messageId,
        state.targetContent,
        state.totalTokens,
      );
      onMessagePresented?.call(messageId);
      onStreamTick?.call();
    }
  }

  /// Let the smooth-stream buffer catch up before the reply is finalized.
  ///
  /// Finishing a stream flushes whatever the smoothing buffer has not shown
  /// yet in a single frame. While the timeline is pinned to the bottom that
  /// lands as one large jump right at the end of the reply — a fast or bursty
  /// provider can leave hundreds of characters (several hundred pixels) in the
  /// buffer. Waiting for the regular throttle tick to drain it keeps the tail
  /// moving at streaming speed. The budget bounds how long finalization can be
  /// delayed; anything still buffered afterwards is flushed as before.
  Future<void> drainSmoothStream(
    String messageId, {
    Duration budget = const Duration(milliseconds: 400),
  }) async {
    final state = _streamSmoothStates[messageId];
    if (state == null) return;
    _applyContentBuilder(state);
    if (!_isPresented(state.conversationId)) return;
    _ensureStreamTimer(messageId);
    final maxTicks =
        budget.inMicroseconds ~/ _streamThrottleInterval.inMicroseconds;
    for (var tick = 0; tick < maxTicks; tick++) {
      if (state.targetContent == state.visibleContent) return;
      await Future<void>.delayed(_streamThrottleInterval);
      // The scheduled tick owns publishing. Bail out if it was cancelled, the
      // message was cleaned up, or the user switched away meanwhile.
      if (!identical(_streamSmoothStates[messageId], state)) return;
      if (_streamThrottleTimers[messageId] == null) return;
      if (!_isPresented(state.conversationId)) return;
    }
  }

  String? _flushPendingStreamUpdate(String messageId) {
    final state = _streamSmoothStates[messageId];
    if (state == null) return null;
    _applyContentBuilder(state);
    final sameConversation = _isPresented(state.conversationId);
    final content = state.flushTargetContent();
    if (sameConversation &&
        (content != null || state.reasoningDirty || state.partsDirty)) {
      _publishSmoothStreamContent(
        messageId,
        state,
        content ?? state.visibleContent,
      );
    } else if (content != null) {
      state.updateMessageInList?.call(
        messageId,
        state.targetContent,
        state.totalTokens,
      );
    }
    return content ?? state.visibleContent;
  }

  /// Get pending stream content for a message.
  String? getPendingStreamContent(String messageId) {
    final state = _streamSmoothStates[messageId];
    if (state == null) return null;
    _applyContentBuilder(state);
    return state.targetContent;
  }

  /// Set pending stream content (used by inline image sanitizer).
  void setPendingStreamContent(String messageId, String content) {
    final state = _streamSmoothStates.putIfAbsent(
      messageId,
      _StreamSmoothState.new,
    );
    state
      ..targetContent = content
      ..contentDirty = false
      ..contentBuilder = () => content;
    _ensureStreamTimer(messageId);
  }

  /// Clean up stream throttle timers for a message.
  void _cleanupStreamTimers(String messageId) {
    _flushPendingStreamUpdate(messageId);
    _streamThrottleTimers[messageId]?.cancel();
    _streamThrottleTimers.remove(messageId);
    _streamSmoothStates.remove(messageId);
    _inlineImageSanitizeTimers[messageId]?.cancel();
    _inlineImageSanitizeTimers.remove(messageId);
    _inlineImageSanitizing.remove(messageId);
  }

  /// Clean up timers for a message (public API).
  void cleanupTimers(String messageId) {
    _cleanupStreamTimers(messageId);
  }

  /// Remove the streaming content notifier for a message.
  ///
  /// This must be called AFTER onMessagesChanged to avoid a race where
  /// the UI rebuilds without the notifier and falls back to stale
  /// message.content (which may still be empty).
  /// Idempotent: safe to call multiple times.
  void removeStreamingNotifier(String messageId) {
    streamingContentNotifier.removeNotifier(messageId);
  }

  /// Cancel timers except those belonging to retained generation runs.
  void _cancelAllTimers({Set<String> keepMessageIds = const {}}) {
    bool discardTimer(String id, Timer? timer) {
      if (keepMessageIds.contains(id)) return false;
      timer?.cancel();
      return true;
    }

    _streamThrottleTimers.removeWhere(discardTimer);
    _streamSmoothStates.removeWhere((id, _) => !keepMessageIds.contains(id));
    _inlineImageSanitizeTimers.removeWhere(discardTimer);
    _inlineImageSanitizing.removeWhere((id) => !keepMessageIds.contains(id));
  }

  // ============================================================================
  // Inline Image Sanitization
  // ============================================================================

  /// Schedule inline base64 image sanitization.
  void scheduleInlineImageSanitize(
    String messageId, {
    String? latestContent,
    bool immediate = false,
    required Future<void> Function(String messageId, String sanitizedContent)
    onSanitized,
  }) {
    // Quick pre-check to avoid needless timers
    final snapshot = latestContent ?? '';
    if (snapshot.isEmpty ||
        !snapshot.contains('data:image') ||
        !snapshot.contains('base64,')) {
      return;
    }

    // Debounce per message
    _inlineImageSanitizeTimers[messageId]?.cancel();
    _inlineImageSanitizeTimers[messageId] = Timer(
      immediate ? Duration.zero : _inlineImageSanitizeDelay,
      () async {
        if (_inlineImageSanitizing.contains(messageId)) return;
        _inlineImageSanitizing.add(messageId);
        try {
          String current = latestContent ?? '';
          if (current.isEmpty ||
              !current.contains('data:image') ||
              !current.contains('base64,')) {
            return;
          }

          final sanitized =
              await MarkdownMediaSanitizer.replaceInlineBase64Images(current);
          if (sanitized == current) return;

          // Keep throttled UI updates in sync.
          setPendingStreamContent(messageId, sanitized);
          await onSanitized(messageId, sanitized);
        } catch (_) {
          // Swallow errors to avoid crashing streaming UI
        } finally {
          _inlineImageSanitizing.remove(messageId);
          _inlineImageSanitizeTimers.remove(messageId);
        }
      },
    );
  }

  // ============================================================================
  // Stream Chunk Processing
  // ============================================================================

  /// A reasoning item can be active without a public summary.
  void handleReasoningStart(String id, StreamingState state) {
    final receivedAt = state.reasoningReceivedAt.remove(id) ?? DateTime.now();
    if (!state.ctx.supportsReasoning || state.finishHandled) return;
    state.reasoningStartAt ??= receivedAt;
    if (!state.ctx.streamOutput) return;
    _beginReasoning(id, state, startedAt: receivedAt);
    _scheduleReasoningUpdate(state, activityChanged: true);
    _notifyReasoningHeight(state.messageId, state.conversationId);
  }

  void handleReasoningEnd(String id, StreamingState state) {
    if (state.finishHandled) return;
    final segment = state.reasoningById.remove(id);
    if (segment == null) return;
    segment.finishedAt ??= DateTime.now();
    if (getSettingsProvider().autoCollapseThinking) segment.expanded = false;
    if (!state.reasoningById.values.any((part) => part.finishedAt == null)) {
      final reasoning = _reasoning[state.messageId];
      if (reasoning != null) {
        reasoning.finishedAt = segment.finishedAt;
        if (getSettingsProvider().autoCollapseThinking) {
          reasoning.expanded = false;
        }
      }
    }
    _scheduleReasoningUpdate(state, activityChanged: true);
    _notifyReasoningHeight(state.messageId, state.conversationId);
  }

  ReasoningSegmentData _beginReasoning(
    String id,
    StreamingState state, {
    DateTime? startedAt,
  }) {
    final messageId = state.messageId;
    final now = startedAt ?? DateTime.now();
    final initialExpanded = !getSettingsProvider().autoCollapseThinking;
    final reasoning = _reasoning.putIfAbsent(
      messageId,
      () => ReasoningData()..expanded = initialExpanded,
    );
    reasoning.startAt ??= now;
    reasoning.finishedAt = null;
    final segment = state.reasoningById.putIfAbsent(id, () {
      final segment = ReasoningSegmentData()
        ..startAt = now
        ..expanded = initialExpanded
        ..toolStartIndex = (_toolParts[messageId]?.length ?? 0);
      (_reasoningSegments[messageId] ??= []).add(segment);
      return segment;
    });
    segment.finishedAt = null;
    return segment;
  }

  void _scheduleReasoningUpdate(
    StreamingState state, {
    bool activityChanged = false,
  }) {
    final reasoning = _reasoning[state.messageId];
    if (reasoning == null) return;
    final smooth = _streamSmoothStates.putIfAbsent(
      state.messageId,
      _StreamSmoothState.new,
    );
    smooth
      ..conversationId = state.conversationId
      ..pendingReasoning = reasoning
      ..pendingReasoningStartAt = reasoning.startAt
      ..contentSplitOffsets = state.contentSplitOffsets
      ..reasoningCountAtSplit = state.reasoningCountAtSplit
      ..toolCountAtSplit = state.toolCountAtSplit
      ..reasoningDirty = true;
    smooth.reasoningActivityDirty |= activityChanged;
    streamingContentNotifier.getNotifier(state.messageId);
    _ensureStreamTimer(state.messageId);
  }

  /// Process a reasoning chunk from stream, sharing its item's activity state.
  Future<void> handleReasoningChunk(
    String reasoning,
    StreamingState state, {
    required String id,
  }) async {
    if (reasoning.isEmpty ||
        !state.ctx.supportsReasoning ||
        state.finishHandled) {
      return;
    }

    if (state.ctx.streamOutput) {
      _beginReasoning(id, state).appendText(reasoning);
      _reasoning[state.messageId]!.appendText(reasoning);
      _scheduleReasoningUpdate(state);
    } else {
      state.reasoningStartAt ??= DateTime.now();
      state.appendBufferedReasoning(reasoning);
    }
  }

  /// Process a tool-call [StreamChunk] (Start placeholder or End with args).
  void handleToolCallsChunk(
    StreamChunk chunk,
    StreamingState state, {
    required void Function(Map<String, dynamic> event) recordCall,
  }) {
    final call = _toolCallUiFromChunk(chunk, state);
    if (call == null) return;

    final messageId = state.messageId;
    final conversationId = state.conversationId;

    finishReasoningIfNeeded(messageId);

    final previous = _toolParts[messageId] ?? const <ToolUIPart>[];
    final index = state._toolIndex.lookup(previous, call.id);
    if (index == null ||
        index < 0 ||
        !hasCompletedToolContent(previous[index].content)) {
      final part = ToolUIPart(
        id: call.id,
        toolName: call.name,
        arguments: call.arguments,
        metadata: call.metadata,
        loading: true,
        inputStreaming: chunk is ToolCallStart,
      );
      _storeToolPart(
        state,
        previous,
        index,
        index == null || index < 0 ? previous.length : index,
        part,
      );
    }
    _toolPartsChanged(
      messageId,
      conversationId,
      state.contentSplitOffsets,
      state.reasoningCountAtSplit,
      state.toolCountAtSplit,
    );

    recordCall({
      'id': call.id,
      'name': call.name,
      'arguments': call.arguments,
      'content': null,
      if (chunk is ServerToolStart) 'server': true,
      if (call.metadata != null && call.metadata!.isNotEmpty)
        'metadata': call.metadata,
    });
  }

  /// Show a workspace step's title, and a command as it is typed, while the
  /// call's arguments still stream.
  void handleToolCallDelta(String id, StreamingState state) {
    final previous = _toolParts[state.messageId];
    if (previous == null) return;
    final index = state._toolIndex.lookup(previous, id);
    if (index == null || index < 0) return;
    final current = previous[index];
    if (!current.loading) return;
    // Some OpenAI-compatible streams send the call id first and the tool's
    // name in a later event.
    final name = current.toolName.isNotEmpty
        ? current.toolName
        : (state.pendingToolNames[id] ?? '');
    final preview = name == 'delegate'
        ? state.partsHandler.delegatePreview(id)
        : workspaceToolPreviewArguments(
            name,
            state.partsHandler.toolInputHead(id),
          );
    if (name == current.toolName &&
        (preview == null || mapEquals(preview, current.arguments))) {
      return;
    }
    _storeToolPart(
      state,
      previous,
      index,
      index,
      ToolUIPart(
        id: current.id,
        toolName: name,
        arguments: preview ?? current.arguments,
        metadata: current.metadata,
        loading: true,
        inputStreaming: true,
      ),
    );
    _toolPartsChanged(
      state.messageId,
      state.conversationId,
      state.contentSplitOffsets,
      state.reasoningCountAtSplit,
      state.toolCountAtSplit,
    );
  }

  /// Process a tool-result [StreamChunk] (local result, server tool, or citations).
  Future<void> handleToolResultsChunk(
    StreamChunk chunk,
    StreamingState state, {
    required Future<void> Function(
      String messageId, {
      required String id,
      required String name,
      required Map<String, dynamic> arguments,
      String? content,
      Map<String, dynamic>? metadata,
    })
    upsertToolEventInDb,
  }) async {
    final result = _toolResultUiFromChunk(chunk, state);
    if (result == null) return;

    final messageId = state.messageId;
    final conversationId = state.conversationId;

    final parts = _toolParts[messageId] ?? const <ToolUIPart>[];
    final indexed = state._toolIndex.lookup(parts, result.id);
    var idx = indexed ?? -1;
    if (indexed == null) {
      for (int i = 0; i < parts.length; i++) {
        if (parts[i].loading &&
            (parts[i].id == result.id ||
                (parts[i].id.isEmpty && parts[i].toolName == result.name))) {
          idx = i;
          break;
        }
      }
      if (idx < 0 && result.id.isNotEmpty) {
        for (int i = 0; i < parts.length; i++) {
          if (parts[i].id == result.id) {
            idx = i;
            break;
          }
        }
      }
    }
    final ToolUIPart replacement;
    if (idx >= 0) {
      replacement = ToolUIPart(
        id: parts[idx].id,
        toolName: parts[idx].toolName,
        arguments: result.arguments.isNotEmpty
            ? Map<String, dynamic>.from(result.arguments)
            : parts[idx].arguments,
        content: result.content,
        metadata: result.metadata ?? parts[idx].metadata,
        loading: false,
      );
    } else if (result.id == 'builtin_search' &&
        parts.any(
          (part) => part.id != result.id && part.toolName == result.name,
        )) {
      return;
    } else {
      replacement = ToolUIPart(
        id: result.id,
        toolName: result.name,
        arguments: result.arguments,
        content: result.content,
        metadata: result.metadata,
        loading: false,
      );
    }
    try {
      await upsertToolEventInDb(
        messageId,
        id: result.id,
        name: result.name,
        arguments: Map<String, dynamic>.from(result.arguments),
        content: result.content,
        metadata: result.metadata,
      );
    } catch (_) {}
    _storeToolPart(
      state,
      parts,
      indexed,
      idx < 0 ? parts.length : idx,
      replacement,
    );
    final splits = _contentSplits[messageId];
    _toolPartsChanged(
      messageId,
      conversationId,
      splits?.offsets,
      splits?.reasoningCounts,
      splits?.toolCounts,
    );
  }

  void _storeToolPart(
    StreamingState state,
    List<ToolUIPart> previous,
    int? indexed,
    int index,
    ToolUIPart part,
  ) {
    if (indexed != null) {
      final next = ToolPartSnapshot.withPart(previous, index, part);
      state._toolIndex.record(next, index, part.id);
      _toolParts[state.messageId] = next;
      return;
    }
    final updated = List<ToolUIPart>.of(previous);
    if (index == updated.length) {
      updated.add(part);
    } else {
      updated[index] = part;
    }
    _toolParts[state.messageId] = ToolPartSnapshot(
      dedupeToolPartsList(updated),
    );
  }

  void _toolPartsChanged(
    String messageId,
    String conversationId,
    List<int>? offsets,
    List<int>? reasoningCounts,
    List<int>? toolCounts,
  ) {
    if (_isPresented(conversationId)) {
      final smooth = _streamSmoothStates[messageId];
      if (smooth != null) {
        smooth.toolsDirty = false;
        smooth.heightDirty = false;
      }
      streamingContentNotifier.notifyToolPartsUpdated(
        messageId,
        contentSplitOffsets: offsets,
        reasoningCountAtSplit: reasoningCounts,
        toolCountAtSplit: toolCounts,
      );
      return;
    }
    final smooth = _streamSmoothStates.putIfAbsent(
      messageId,
      _StreamSmoothState.new,
    );
    smooth
      ..conversationId = conversationId
      ..toolsDirty = true
      ..contentSplitOffsets = offsets
      ..reasoningCountAtSplit = reasoningCounts
      ..toolCountAtSplit = toolCounts;
  }

  void _notifyReasoningHeight(String messageId, String? conversationId) {
    if (conversationId == null || _isPresented(conversationId)) {
      streamingContentNotifier.notifyToolHeightChanged(messageId);
      return;
    }
    final smooth = _streamSmoothStates.putIfAbsent(
      messageId,
      _StreamSmoothState.new,
    );
    smooth
      ..conversationId = conversationId
      ..heightDirty = true;
  }

  ({
    String id,
    String name,
    Map<String, dynamic> arguments,
    Map<String, dynamic>? metadata,
  })?
  _toolCallUiFromChunk(StreamChunk chunk, StreamingState state) {
    switch (chunk) {
      case ToolCallStart(:final id, :final toolName, :final metadata):
        return (
          id: id,
          name: toolName.isNotEmpty
              ? toolName
              : (state.pendingToolNames[id] ?? ''),
          arguments: const <String, dynamic>{},
          metadata: metadata,
        );
      case ServerToolStart(
        :final id,
        :final toolName,
        :final input,
        :final metadata,
      ):
        return (
          id: id,
          name: toolName.isNotEmpty
              ? toolName
              : (state.pendingToolNames[id] ?? ''),
          arguments: _argumentsFromInputOrHandler(input, state, id),
          metadata: metadata,
        );
      case ToolCallEnd(:final id):
        final fromHandler = _toolPayloadFromHandler(state, id);
        return (
          id: id,
          name: (fromHandler?['name'] ?? state.pendingToolNames[id] ?? '')
              .toString(),
          arguments: _mapOrEmpty(fromHandler?['arguments']),
          metadata: _mapOrNull(fromHandler?['metadata']),
        );
      default:
        return null;
    }
  }

  ({
    String id,
    String name,
    Map<String, dynamic> arguments,
    String content,
    Map<String, dynamic>? metadata,
  })?
  _toolResultUiFromChunk(StreamChunk chunk, StreamingState state) {
    switch (chunk) {
      case ServerToolEnd(
        :final id,
        :final input,
        :final output,
        :final status,
        :final metadata,
      ):
        final fromHandler = _toolPayloadFromHandler(state, id);
        return (
          id: id,
          name: _toolResultName(state, id),
          arguments: _argumentsFromInputOrHandler(input, state, id),
          content: _contentFromOutputOrHandler(
            output,
            fromHandler,
            fallback: status.name,
          ),
          metadata: metadata ?? _mapOrNull(fromHandler?['metadata']),
        );
      case ToolCallResult(:final id, :final output, :final metadata):
        final fromHandler = _toolPayloadFromHandler(state, id);
        return (
          id: id,
          name: _toolResultName(
            state,
            id,
            fromHandler: (fromHandler?['name'] ?? '').toString(),
          ),
          arguments: _mapOrEmpty(fromHandler?['arguments']),
          content: _toolOutputText(output),
          metadata: metadata,
        );
      case Annotations(:final id, :final annotations):
        if (annotations.isEmpty) return null;
        final existingId = _lastSearchToolId(state);
        final resolvedId =
            existingId ?? (id.isNotEmpty ? id : 'builtin_search');
        final fromHandler =
            _toolPayloadFromHandler(state, resolvedId) ??
            (id.isNotEmpty ? _toolPayloadFromHandler(state, id) : null);
        final incoming = [
          for (final citation in annotations.whereType<UrlCitationAnnotation>())
            <String, dynamic>{
              'url': citation.url,
              if (citation.title.isNotEmpty) 'title': citation.title,
            },
        ];
        return (
          id: resolvedId,
          name: existingId == null
              ? ((fromHandler?['name'] ?? 'builtin_search').toString())
              : (_existingToolName(state, existingId) ??
                    (fromHandler?['name'] ?? 'search_web').toString()),
          arguments: _mapOrEmpty(fromHandler?['arguments']),
          content: jsonEncode(
            StreamChunkHandler.mergeSearchItems(
              fromHandler?['content'],
              incoming,
            ),
          ),
          metadata: _mapOrNull(fromHandler?['metadata']),
        );
      default:
        return null;
    }
  }

  Map<String, dynamic> _argumentsFromInputOrHandler(
    Object? input,
    StreamingState state,
    String id,
  ) {
    final fromInput = _mapOrEmpty(input);
    if (fromInput.isNotEmpty) return fromInput;
    return _mapOrEmpty(_toolPayloadFromHandler(state, id)?['arguments']);
  }

  static String _contentFromOutputOrHandler(
    Object? output,
    Map<String, dynamic>? fromHandler, {
    required String fallback,
  }) {
    if (output != null) return _toolOutputText(output);
    final fromHandlerContent = fromHandler?['content'];
    if (fromHandlerContent != null) {
      final text = fromHandlerContent is String
          ? fromHandlerContent
          : jsonEncode(fromHandlerContent);
      if (text.isNotEmpty) return text;
    }
    return fallback;
  }

  Map<String, dynamic>? _toolPayloadFromHandler(
    StreamingState state,
    String id,
  ) => state.partsHandler.toolPayload(id);

  String _toolResultName(
    StreamingState state,
    String id, {
    String? fromHandler,
  }) {
    final name =
        state.pendingToolNames.remove(id) ??
        (fromHandler != null && fromHandler.isNotEmpty ? fromHandler : null) ??
        _existingToolName(state, id) ??
        '';
    if (name.isNotEmpty) return name;
    if (id == 'builtin_search') return 'builtin_search';
    return '';
  }

  String? _lastSearchToolId(StreamingState state) {
    for (final part
        in (_toolParts[state.messageId] ?? const <ToolUIPart>[]).reversed) {
      if ((part.toolName == 'search_web' ||
              part.toolName == 'builtin_search') &&
          part.id.isNotEmpty) {
        return part.id;
      }
    }
    for (final part in state.partsHandler.parts.reversed) {
      if (part is! ToolCallPart) continue;
      try {
        final decoded = jsonDecode(part.payloadJson);
        if (decoded is! Map) continue;
        final name = (decoded['name'] ?? '').toString();
        if (name != 'search_web' && name != 'builtin_search') continue;
        final toolId = (decoded['id'] ?? '').toString();
        if (toolId.isNotEmpty) return toolId;
      } catch (_) {}
    }
    return null;
  }

  String? _existingToolName(StreamingState state, String id) {
    for (final part in _toolParts[state.messageId] ?? const <ToolUIPart>[]) {
      if (part.id == id && part.toolName.isNotEmpty) return part.toolName;
    }
    return null;
  }

  static Map<String, dynamic> _mapOrEmpty(Object? value) {
    if (value is Map) return value.cast<String, dynamic>();
    return const <String, dynamic>{};
  }

  static Map<String, dynamic>? _mapOrNull(Object? value) {
    if (value is Map) return value.cast<String, dynamic>();
    return null;
  }

  static String _toolOutputText(Object? output) {
    if (output == null) return '';
    if (output is String) return output;
    return jsonEncode(output);
  }

  /// Finish reasoning segment when content starts arriving.
  Future<void> finishReasoningOnContent(
    StreamingState state, {
    required Future<void> Function(
      String messageId, {
      String? reasoningText,
      DateTime? reasoningFinishedAt,
      String? reasoningSegmentsJson,
    })
    updateReasoningInDb,
  }) async {
    final messageId = state.messageId;

    final r = _reasoning[messageId];
    if (r != null && r.startAt != null && r.finishedAt == null) {
      r.finishedAt = DateTime.now();
      final autoCollapse = getSettingsProvider().autoCollapseThinking;
      if (autoCollapse) {
        r.expanded = false;
      }
      _reasoning[messageId] = r;
      await updateReasoningInDb(
        messageId,
        reasoningText: r.text,
        reasoningFinishedAt: r.finishedAt,
      );
      _safeNotifyStateChanged();
    }

    final segments = _reasoningSegments[messageId];
    if (segments != null &&
        segments.isNotEmpty &&
        segments.last.finishedAt == null) {
      segments.last.finishedAt = DateTime.now();
      final autoCollapse = getSettingsProvider().autoCollapseThinking;
      if (autoCollapse) {
        segments.last.expanded = false;
      }
      _reasoningSegments[messageId] = segments;
      _safeNotifyStateChanged();
      await updateReasoningInDb(
        messageId,
        reasoningSegmentsJson: serializeReasoningSegmentsWithSplits(segments),
      );
    }
  }

  // NOTE: transformAssistantContent is kept in home_page.dart because it uses AssistantRegexScope

  /// Finalize streaming and finish reasoning state.
  Future<void> finalizeReasoningState(
    String messageId, {
    required Future<void> Function(
      String messageId, {
      String? reasoningText,
      DateTime? reasoningFinishedAt,
      String? reasoningSegmentsJson,
    })
    updateReasoningInDb,
  }) async {
    // Finish reasoning data
    final r = _reasoning[messageId];
    if (r != null) {
      r.finishedAt ??= DateTime.now();
      final autoCollapse = getSettingsProvider().autoCollapseThinking;
      if (autoCollapse) {
        r.expanded = false;
      }
      _reasoning[messageId] = r;
      _safeNotifyStateChanged();
    }

    // Also finish any unfinished reasoning segments
    final segments = _reasoningSegments[messageId];
    if (segments != null &&
        segments.isNotEmpty &&
        segments.last.finishedAt == null) {
      segments.last.finishedAt = DateTime.now();
      final autoCollapse = getSettingsProvider().autoCollapseThinking;
      if (autoCollapse) {
        segments.last.expanded = false;
      }
      _reasoningSegments[messageId] = segments;
      _safeNotifyStateChanged();
    }

    // Save reasoning segments to database
    if (segments != null && segments.isNotEmpty) {
      await updateReasoningInDb(
        messageId,
        reasoningSegmentsJson: serializeReasoningSegmentsWithSplits(segments),
      );
    }
  }

  /// Check if there are any loading tool parts for a message.
  bool hasLoadingTools(String messageId) {
    return _toolParts[messageId]?.any((p) => p.loading) ?? false;
  }

  // ============================================================================
  // Unified Reasoning Completion
  // ============================================================================

  /// Finishes reasoning for a message if not already finished.
  ///
  /// This is the unified method to handle reasoning completion logic that was
  /// previously duplicated across multiple places in home_page.dart:
  /// - _cancelStreaming (line 597-617)
  /// - _finishReasoningOnContent (line 3738-3770)
  /// - _finishStreaming (line 3886-3917)
  /// - _handleStreamError (line 3954-3970)
  ///
  /// Returns true if any state was actually changed.
  bool finishReasoningIfNeeded(String messageId, {bool forceCollapse = false}) {
    bool changed = false;
    final autoCollapse =
        forceCollapse || getSettingsProvider().autoCollapseThinking;

    // Finish main reasoning data (only when it first finishes, not on subsequent calls)
    final r = _reasoning[messageId];
    if (r != null && r.finishedAt == null) {
      r.finishedAt = DateTime.now();
      if (autoCollapse) {
        r.expanded = false;
      }
      _reasoning[messageId] = r;
      changed = true;
    }
    // NOTE: Removed the "else if" branch that would force collapse on every call.
    // This allows users to expand reasoning during content streaming without it
    // being immediately collapsed again.

    // Terminal/content/tool transitions also close items missing an explicit end.
    final segments = _reasoningSegments[messageId];
    if (segments != null &&
        (changed ||
            (segments.isNotEmpty && segments.last.finishedAt == null))) {
      for (final segment in segments) {
        if (segment.finishedAt == null) {
          segment.finishedAt = DateTime.now();
          if (autoCollapse) {
            segment.expanded = false;
          }
          changed = true;
        }
      }
    }

    if (changed) {
      _notifyReasoningHeight(
        messageId,
        _streamSmoothStates[messageId]?.conversationId,
      );
      _safeNotifyStateChanged();
    }
    return changed;
  }

  /// Encode the current reasoning when a durable checkpoint actually needs it.
  String? reasoningSegmentsForCheckpoint(String messageId) {
    final segments = _reasoningSegments[messageId];
    final details = _reasoningDetails[messageId];
    if (segments == null && details == null) return null;
    return serializeReasoningSegmentsWithSplits(
      segments ?? const [],
      reasoningDetails: details,
    );
  }

  // ============================================================================
  // Restoration from Database
  // ============================================================================

  /// Restore UI state for a message from its persisted data.
  ///
  /// Runs only on the first restore per message (until its state is cleared),
  /// so paging passes that re-walk the whole window only process messages that
  /// newly entered it.
  void restoreMessageUiState(
    ChatMessage message, {
    required List<Map<String, dynamic>> Function(String messageId)
    getToolEventsFromDb,
  }) {
    if (message.role != 'assistant') return;
    if (!_restoredUiMessageIds.add(message.id)) return;

    final messageId = message.id;

    // Restore reasoning state
    final txt = message.reasoningText ?? '';
    if (txt.isNotEmpty ||
        message.reasoningStartAt != null ||
        message.reasoningFinishedAt != null) {
      final rd = ReasoningData();
      rd.text = txt;
      rd.startAt = message.reasoningStartAt;
      // If finishedAt is null but startAt exists, the stream was interrupted
      // (e.g. app force-quit mid-reasoning); treat reasoning as finished to
      // avoid an infinite timer.
      rd.finishedAt = message.reasoningFinishedAt ?? message.reasoningStartAt;
      rd.expanded = false;
      _reasoning[messageId] = rd;
    }

    restoreToolParts(messageId, getToolEventsFromDb);

    // Restore reasoning segments (single JSON decode shared by all views)
    final payload = _decodedReasoningPayloadFor(
      messageId,
      message.reasoningSegmentsJson,
    );
    if (payload.segments.isNotEmpty) {
      // Copy: stream handlers mutate the stored list in place, which must not
      // leak back into the memoized payload.
      _reasoningSegments[messageId] = List<ReasoningSegmentData>.of(
        payload.segments,
      );
    }
    final contentSplits = payload.contentSplits;
    if (contentSplits != null) {
      _contentSplits[messageId] = contentSplits;
    }

    // Restore vendor reasoning details (thinking signatures) for API replays
    final details = payload.reasoningDetails;
    if (details != null) {
      _reasoningDetails[messageId] = details;
    }
    final expanded = _offWindowExpansion.remove(messageId);
    if (expanded != null) {
      if (expanded.reasoning != null && _reasoning[messageId] != null) {
        _reasoning[messageId]!.expanded = expanded.reasoning!;
      }
      final segments =
          _reasoningSegments[messageId] ?? const <ReasoningSegmentData>[];
      for (
        var i = 0;
        i < segments.length && i < expanded.segments.length;
        i++
      ) {
        segments[i].expanded = expanded.segments[i];
      }
    }
  }

  /// Rebuild a finished tool card without resetting reasoning expansion or scroll state.
  void restoreToolParts(
    String messageId,
    List<Map<String, dynamic>> Function(String) readEvents,
  ) {
    try {
      final events = dedupeToolEvents(readEvents(messageId));
      if (events.isNotEmpty) {
        _toolParts[messageId] = ToolPartSnapshot(
          events
              .map(
                (e) => ToolUIPart(
                  id: (e['id'] ?? '').toString(),
                  toolName: (e['name'] ?? '').toString(),
                  arguments:
                      (e['arguments'] as Map?)?.cast<String, dynamic>() ??
                      const <String, dynamic>{},
                  content: (e['content']?.toString().isNotEmpty == true)
                      ? e['content'].toString()
                      : null,
                  metadata: e['metadata'] is Map
                      ? Map<String, dynamic>.from(e['metadata'] as Map)
                      : null,
                  loading: !(e['content']?.toString().isNotEmpty == true),
                ),
              )
              .toList(),
        );
      }
    } catch (_) {}
  }

  _DecodedReasoningPayload _decodedReasoningPayloadFor(
    String messageId,
    String? json,
  ) {
    final cached = _decodedReasoningPayloads[messageId];
    if (cached != null && cached.source == json) return cached;
    final payload = _DecodedReasoningPayload.decode(json);
    _reasoningPayloadDecodeCount++;
    _decodedReasoningPayloads[messageId] = payload;
    return payload;
  }

  // ============================================================================
  // Disposal
  // ============================================================================

  /// Dispose of all resources.
  void dispose() {
    _subtaskViews.clear();
    _cancelAllTimers();
    streamingContentNotifier.dispose();
  }
}

// ============================================================================
// Data Classes
// ============================================================================

/// Context object for message generation.
class GenerationContext {
  GenerationContext({
    required this.assistantMessage,
    required this.apiMessages,
    this.contextUsageConfiguration,
    this.contextUsageRevision,
    this.imageContext,
    required this.userImagePaths,
    required this.providerKey,
    required this.modelId,
    required this.assistant,
    required this.settings,
    required this.config,
    required this.toolDefs,
    this.delegationModels = const {},
    this.onToolCall,
    this.extraHeaders,
    this.extraBody,
    this.serviceTier,
    required this.supportsReasoning,
    required this.enableReasoning,
    required this.streamOutput,
    this.ocrActive = false,
    this.generateTitleOnFinish = true,
    this.generationRunId,
    this.isContinuation = false,
    this.scheduled = false,
    this.scheduledNotify = true,
    this.scheduledPreview = true,
  });

  final ChatMessage assistantMessage;
  final List<Map<String, dynamic>> apiMessages;
  final Object? contextUsageConfiguration;
  final int? contextUsageRevision;
  final RequestImageContext? imageContext;
  final List<String> userImagePaths;
  final String providerKey;
  final String modelId;
  final dynamic assistant;
  final SettingsProvider settings;
  final ProviderConfig config;
  final List<Map<String, dynamic>> toolDefs;
  final Map<String, SubagentModel> delegationModels;
  final ToolCallHandler? onToolCall;
  final Map<String, String>? extraHeaders;
  final Map<String, dynamic>? extraBody;
  final String? serviceTier;
  final bool supportsReasoning;
  final bool enableReasoning;
  final bool streamOutput;
  final bool ocrActive;
  final bool generateTitleOnFinish;
  final String? generationRunId;

  /// This request resumes an existing message after a recovered tool answer.
  final bool isContinuation;
  final bool scheduled;
  final bool scheduledNotify, scheduledPreview;
}

/// Looks up named tool cards in the active run's current UI snapshot.
class _StreamingToolIndex {
  List<ToolUIPart>? _source;
  final _byId = <String, int>{};
  bool _canonical = false;

  /// Null requests full deduplication for anonymous or ambiguous records.
  int? lookup(List<ToolUIPart> parts, String id) {
    if (id.isEmpty || id != id.trim()) return null;
    if (!identical(parts, _source)) {
      _source = parts;
      _byId.clear();
      _canonical = true;
      for (var i = 0; i < parts.length; i++) {
        final key = parts[i].id;
        if (key.isEmpty || key != key.trim() || _byId.containsKey(key)) {
          _canonical = false;
          break;
        }
        _byId[key] = i;
      }
    }
    return _canonical ? (_byId[id] ?? -1) : null;
  }

  void record(List<ToolUIPart> source, int index, String id) {
    _source = source;
    _byId[id] = index;
  }
}

/// State object for streaming message generation.
class StreamingState {
  RequestToolDeclarations? appControlDeclarations;
  VoidCallback? stopWatchingProfileAccess;
  StreamingState(this.ctx, {this.responsesTurnPrefix, this.claudeTurnPrefix})
    : totalTokens = ctx.assistantMessage.totalTokens ?? 0,
      firstResponseMs = ctx.assistantMessage.firstResponseMs,
      firstTokenMs = ctx.assistantMessage.firstTokenMs,
      _previousUsage = ctx.assistantMessage.requestCount == 1
          ? ctx.assistantMessage.tokenUsage.withInferredSplit()
          : ctx.assistantMessage.tokenUsage,
      partsHandler = StreamChunkHandler(seed: ctx.assistantMessage.parts)
        ..arrivalText = ctx.assistantMessage.content;

  final GenerationContext ctx;
  final _toolIndex = _StreamingToolIndex();

  /// Immutable native history already owned by this message before resuming.
  final String? responsesTurnPrefix;
  final String? claudeTurnPrefix;
  String get fullContentRaw => partsHandler.arrivalText;
  set fullContentRaw(String text) => partsHandler.arrivalText = text;
  bool get hasContent => partsHandler.hasArrivalText;

  void handleChunk(StreamChunk chunk) =>
      partsHandler.handle(chunk, captureArrivalText: !finishHandled);

  int totalTokens;
  TokenUsage? get usage {
    final current = partsHandler.usage;
    return current != null && current.hasReportedTokens
        ? current.withInferredSplit()
        : null;
  }

  final TokenUsage _previousUsage;
  List<TokenUsage> get requestUsages {
    final previous = ctx.assistantMessage;
    final completed = partsHandler.completedRequests;
    final hasPrevious =
        _previousUsage.totalTokens > 0 ||
        previous.finishUsage?.dispatchedAtMicros != null ||
        previous.requestUsages.isNotEmpty;
    if (!hasPrevious && completed.isEmpty && (requestCount ?? 0) <= 1) {
      return const [];
    }
    // A continuation may start from a message without request boundaries.
    // Never count that older aggregate as one long prompt.
    if (hasPrevious &&
        previous.requestUsages.isEmpty &&
        previous.requestCount != 1) {
      return const [];
    }
    final requests = [
      if (previous.requestUsages.isNotEmpty)
        ...previous.requestUsages
      else if (hasPrevious)
        _previousUsage.copyWith(
          dispatchedAtMicros: previous.finishUsage?.dispatchedAtMicros,
        ),
      ...completed,
      if (usage case final current?) current,
    ];
    // An unsuccessful retry or continuation can leave one served request
    // across multiple attempts. Keep its time even when the last attempt failed.
    if (requests.length == 1 &&
        (requestCount ?? 0) > 1 &&
        requests.single.dispatchedAtMicros != null) {
      return requests;
    }
    return requests.length > 1 ? requests : const [];
  }

  TokenUsage? get totalUsage {
    final current = partsHandler.totalUsage;
    // Answering a tool question can resume the same persisted message.
    return _previousUsage.hasReportedTokens
        ? _previousUsage + (current ?? const TokenUsage())
        : current;
  }

  final StreamTextBuffer _bufferedReasoning = StreamTextBuffer();
  String get bufferedReasoning => _bufferedReasoning.value;
  set bufferedReasoning(String text) => _bufferedReasoning.value = text;
  void appendBufferedReasoning(String delta) => _bufferedReasoning.add(delta);
  DateTime? reasoningStartAt;
  bool finishHandled = false;
  bool terminalPersisted = false;
  bool titleQueued = false;
  int _dispatchedRequests = 0;
  bool get requestDispatched => _dispatchedRequests > 0;
  void recordRequestDispatch() {
    _dispatchedRequests++;
    partsHandler.startRequest();
  }

  int? get requestCount {
    final previous = ctx.assistantMessage.requestCount;
    // Resuming a historical reply cannot recover its earlier request count.
    if (ctx.isContinuation && previous == null) return null;
    if (_dispatchedRequests == 0) return previous;
    return (previous ?? 0) + _dispatchedRequests;
  }

  DateTime? requestStartedAt;
  DateTime? requestFinishedAt;
  int? firstResponseMs;
  int? firstTokenMs;
  final Map<String, DateTime> reasoningReceivedAt = {};

  /// Whole-generation elapsed time, including waiting and reasoning. A tool
  /// answer can resume the same message, so keep time spent in earlier runs.
  int? get durationMs {
    final previous = ctx.assistantMessage.durationMs;
    final elapsed = _requestElapsedMs(requestFinishedAt ?? DateTime.now());
    return elapsed == null ? previous : (previous ?? 0) + elapsed;
  }

  int? _requestElapsedMs(DateTime end) {
    final start = requestStartedAt;
    if (start == null) return null;
    final elapsed = end.difference(start).inMilliseconds;
    // Device clock rollback must not persist a negative duration.
    return elapsed < 0 ? null : elapsed;
  }

  /// Capture arrival before queued database work or UI updates can delay it.
  void recordStreamArrival(StreamChunk chunk) {
    if (requestFinishedAt != null) return;
    if (chunk is Usage) {
      // Dispatch callbacks can run while the previous request's UI events are
      // queued. Record usage on arrival so it belongs to the right request.
      partsHandler.handle(chunk);
      totalTokens = totalUsage?.totalTokens ?? 0;
    }
    if (!ctx.streamOutput) return;
    final receivedAt = DateTime.now();
    if (chunk is ReasoningStart) {
      reasoningReceivedAt.putIfAbsent(chunk.id, () => receivedAt);
    }
    if ((firstResponseMs != null && firstTokenMs != null) ||
        ctx.isContinuation) {
      return;
    }
    final hasOutput = switch (chunk) {
      TextDelta(:final text) || ReasoningDelta(:final text) => text.isNotEmpty,
      ToolCallStart(:final toolName) ||
      ServerToolStart(:final toolName) => toolName.isNotEmpty,
      ToolCallDelta(:final toolNameDelta, :final inputDelta) =>
        toolNameDelta.isNotEmpty || inputDelta.isNotEmpty,
      ServerToolInputDelta(:final inputDelta) => inputDelta.isNotEmpty,
      ImageDelta(:final data) || ImageSnapshot(:final data) => data.isNotEmpty,
      GeneratedFile(:final uri) => uri.isNotEmpty,
      _ => false,
    };
    if (hasOutput || chunk is ReasoningStart) {
      final elapsed = _requestElapsedMs(receivedAt);
      firstResponseMs ??= elapsed;
      if (hasOutput) firstTokenMs ??= elapsed;
    }
  }

  /// Freeze before UI draining, persistence or cancellation cleanup.
  void finishRequestTiming() => requestFinishedAt ??= DateTime.now();
  bool stopRequested = false;
  final Map<String, String> pendingToolNames = <String, String>{};
  List<int> contentSplitOffsets = <int>[];
  List<int> reasoningCountAtSplit = <int>[];
  List<int> toolCountAtSplit = <int>[];
  final StreamChunkHandler partsHandler;
  final Map<String, ReasoningSegmentData> reasoningById = {};
  final partSnapshots = AssistantPartSnapshots();
  RetryStatus? retryStatus;

  String get messageId => ctx.assistantMessage.id;
  String get conversationId => ctx.assistantMessage.conversationId;
}

/// Reasoning data for an assistant message.
class ReasoningData {
  final StreamTextBuffer _text = StreamTextBuffer();
  String get text => _text.value;
  set text(String value) => _text.value = value;
  void appendText(String delta) => _text.add(delta);
  DateTime? startAt;
  DateTime? finishedAt;
  bool expanded = false;
}

/// Reasoning segment data (for interleaved thinking/tool display).
class ReasoningSegmentData {
  final StreamTextBuffer _text = StreamTextBuffer();
  String get text => _text.value;
  set text(String value) => _text.value = value;
  void appendText(String delta) => _text.add(delta);
  DateTime? startAt;
  DateTime? finishedAt;
  bool expanded = true;
  int toolStartIndex = 0;
}

class ContentSplitData {
  const ContentSplitData({
    required this.offsets,
    required this.reasoningCounts,
    required this.toolCounts,
  });

  final List<int> offsets;
  final List<int> reasoningCounts;
  final List<int> toolCounts;

  Map<String, List<int>> toJson() => {
    'offsets': offsets,
    'reasoningCounts': reasoningCounts,
    'toolCounts': toolCounts,
  };
}

ContentSplitData? validateContentSplits(
  List<int>? offsets,
  List<int>? reasoningCounts,
  List<int>? toolCounts,
) {
  if (!contentSplitsAreUsable(offsets, reasoningCounts, toolCounts)) {
    return null;
  }
  return ContentSplitData(
    offsets: List<int>.of(offsets!),
    reasoningCounts: List<int>.of(reasoningCounts!),
    toolCounts: List<int>.of(toolCounts!),
  );
}

/// All views over a persisted reasoningSegmentsJson payload, produced by a
/// single JSON decode.
class _DecodedReasoningPayload {
  const _DecodedReasoningPayload._(
    this.source,
    this.segments,
    this.contentSplits,
    this.reasoningDetails,
  );

  static const _DecodedReasoningPayload _empty = _DecodedReasoningPayload._(
    null,
    <ReasoningSegmentData>[],
    null,
    null,
  );

  factory _DecodedReasoningPayload.decode(String? source) {
    if (source == null || source.isEmpty) return _empty;
    try {
      final decoded = _jsonDecode(source);
      if (decoded is Map<String, dynamic>) {
        final list = decoded['segments'] as List? ?? const [];
        final details = decoded['reasoningDetails'];
        return _DecodedReasoningPayload._(
          source,
          _parseSegments(list),
          _tryParseContentSplits(decoded['contentSplits']),
          details is List && details.isNotEmpty ? details : null,
        );
      }
      if (decoded is List) {
        return _DecodedReasoningPayload._(
          source,
          _parseSegments(decoded),
          null,
          null,
        );
      }
    } catch (_) {}
    return _empty;
  }

  final String? source;
  final List<ReasoningSegmentData> segments;
  final ContentSplitData? contentSplits;
  final dynamic reasoningDetails;

  static List<ReasoningSegmentData> _parseSegments(List list) {
    return list.map((item) {
      final s = ReasoningSegmentData();
      s.text = item['text'] ?? '';
      s.startAt = item['startAt'] != null
          ? DateTime.parse(item['startAt'])
          : null;
      final parsedFinished = item['finishedAt'] != null
          ? DateTime.parse(item['finishedAt'])
          : null;
      // If finishedAt is null but startAt exists, the stream was interrupted;
      // treat segment as finished to avoid an infinite timer on restore.
      s.finishedAt = parsedFinished ?? s.startAt;
      s.expanded = item['expanded'] ?? false;
      s.toolStartIndex = (item['toolStartIndex'] as int?) ?? 0;
      return s;
    }).toList();
  }

  static ContentSplitData? _tryParseContentSplits(dynamic raw) {
    final parsed = tryParseContentSplits(raw);
    if (parsed == null) return null;
    return ContentSplitData(
      offsets: parsed.offsets,
      reasoningCounts: parsed.reasoningCounts,
      toolCounts: parsed.toolCounts,
    );
  }
}

class _StreamSmoothState {
  String conversationId = '';
  String targetContent = '';
  String visibleContent = '';
  String Function()? contentBuilder;
  bool contentDirty = false;
  bool partsDirty = false;
  bool toolsDirty = false;
  bool heightDirty = false;
  bool catchUpOnShow = false;
  List<MessagePart> Function(String visibleText)? partsBuilder;
  int totalTokens = 0;
  List<int>? contentSplitOffsets;
  List<int>? reasoningCountAtSplit;
  List<int>? toolCountAtSplit;
  int? promptTokens;
  int? completionTokens;
  int? cachedTokens;
  int? durationMs;
  ReasoningData? pendingReasoning;
  DateTime? pendingReasoningStartAt;
  bool reasoningDirty = false;
  bool reasoningActivityDirty = false;
  void Function(String messageId, String content, int totalTokens)?
  updateMessageInList;
  final List<int> _recentPickCounts = <int>[];

  /// Characters published by the previous tick, for the acceleration limit.
  int _lastPickCount = 0;

  bool get hasPendingPresentation =>
      heightDirty ||
      toolsDirty ||
      contentDirty ||
      partsDirty ||
      reasoningDirty ||
      targetContent != visibleContent;

  String? takeNextContentSlice({
    required int minCount,
    required int baseCount,
    required int maxCount,
    required double pickRate,
    required int moveAverageLength,
  }) {
    if (targetContent == visibleContent) return null;
    if (!targetContent.startsWith(visibleContent)) {
      visibleContent = targetContent;
      _recentPickCounts.clear();
      _lastPickCount = 0;
      return visibleContent;
    }

    final backlog = targetContent.length - visibleContent.length;
    if (backlog <= 0) return null;
    final pickCount = _nextPickCount(
      backlog: backlog,
      minCount: minCount,
      baseCount: baseCount,
      maxCount: maxCount,
      pickRate: pickRate,
      moveAverageLength: moveAverageLength,
    );
    final nextLength = math.min(
      targetContent.length,
      visibleContent.length + pickCount,
    );
    visibleContent = targetContent.substring(0, nextLength);
    return visibleContent;
  }

  String? flushTargetContent() {
    if (targetContent == visibleContent) return null;
    visibleContent = targetContent;
    _recentPickCounts.clear();
    _lastPickCount = 0;
    return visibleContent;
  }

  int _nextPickCount({
    required int backlog,
    required int minCount,
    required int baseCount,
    required int maxCount,
    required double pickRate,
    required int moveAverageLength,
  }) {
    if (backlog <= minCount) return backlog;

    final rawPick = _rawPickCount(
      backlog: backlog,
      minCount: minCount,
      baseCount: baseCount,
      maxCount: maxCount,
      pickRate: pickRate,
    );
    _recentPickCounts.add(rawPick);
    if (_recentPickCounts.length > moveAverageLength) {
      _recentPickCounts.removeAt(0);
    }

    final average =
        _recentPickCounts.reduce((a, b) => a + b) / _recentPickCounts.length;

    // When the buffer falls far behind — a provider that flushes a large tail
    // chunk is the usual cause — the raw rate approaches "publish everything",
    // and the moving average alone still lets a single tick emit hundreds of
    // characters. On a bottom-pinned timeline that is a screenful of text
    // appearing in one frame. Let the display speed up towards the backlog
    // instead of stepping to it: each tick may publish half again as much as
    // the previous one, and never more than [maxCount].
    final previous = _lastPickCount;
    final accelerationLimit = previous <= minCount
        ? maxCount
        : math.max(minCount, (previous * 1.5).round());
    final limit = math.min(maxCount, accelerationLimit);
    final next = math
        .min(average.round(), limit)
        .clamp(minCount, backlog)
        .toInt();
    _lastPickCount = next;
    return next;
  }

  int _rawPickCount({
    required int backlog,
    required int minCount,
    required int baseCount,
    required int maxCount,
    required double pickRate,
  }) {
    if (backlog <= minCount) return backlog;

    double effectivePickRate;
    if (backlog < baseCount) {
      effectivePickRate = pickRate * backlog / baseCount;
    } else if (backlog >= maxCount) {
      effectivePickRate = math.max((backlog - baseCount) / backlog, pickRate);
    } else {
      final t = (backlog - baseCount) / (maxCount - baseCount);
      effectivePickRate = pickRate + (0.5 - pickRate) * t;
    }

    return math.max(minCount, (backlog * effectivePickRate).round());
  }
}

// ============================================================================
// JSON Helpers (to avoid circular imports)
// ============================================================================

String _jsonEncode(dynamic obj) {
  // Simple implementation without importing dart:convert here
  // The actual import is at the top level
  return _JsonEncoder.encode(obj);
}

dynamic _jsonDecode(String json) {
  return _JsonDecoder.decode(json);
}

class _JsonEncoder {
  static String encode(dynamic obj) {
    if (obj == null) return 'null';
    if (obj is bool) return obj.toString();
    if (obj is num) return obj.toString();
    if (obj is String) return '"${_escapeString(obj)}"';
    if (obj is List) {
      final items = obj.map((e) => encode(e)).join(',');
      return '[$items]';
    }
    if (obj is Map) {
      final entries = obj.entries
          .map((e) => '"${_escapeString(e.key.toString())}":${encode(e.value)}')
          .join(',');
      return '{$entries}';
    }
    return '"${_escapeString(obj.toString())}"';
  }

  static String _escapeString(String s) {
    return s
        .replaceAll('\\', '\\\\')
        .replaceAll('"', '\\"')
        .replaceAll('\n', '\\n')
        .replaceAll('\r', '\\r')
        .replaceAll('\t', '\\t');
  }
}

class _JsonDecoder {
  static dynamic decode(String json) {
    final trimmed = json.trim();
    if (trimmed.isEmpty) return null;
    return _parseValue(trimmed, _Position(0)).value;
  }

  static _ParseResult _parseValue(String json, _Position pos) {
    _skipWhitespace(json, pos);
    if (pos.index >= json.length) return _ParseResult(null, pos.index);

    final c = json[pos.index];
    if (c == '{') return _parseObject(json, pos);
    if (c == '[') return _parseArray(json, pos);
    if (c == '"') return _parseString(json, pos);
    if (c == 't' || c == 'f') return _parseBool(json, pos);
    if (c == 'n') return _parseNull(json, pos);
    return _parseNumber(json, pos);
  }

  static _ParseResult _parseObject(String json, _Position pos) {
    pos.index++; // skip {
    final map = <String, dynamic>{};
    _skipWhitespace(json, pos);
    while (pos.index < json.length && json[pos.index] != '}') {
      _skipWhitespace(json, pos);
      final keyResult = _parseString(json, pos);
      final key = keyResult.value as String;
      _skipWhitespace(json, pos);
      if (json[pos.index] == ':') pos.index++;
      _skipWhitespace(json, pos);
      final valueResult = _parseValue(json, pos);
      map[key] = valueResult.value;
      _skipWhitespace(json, pos);
      if (json[pos.index] == ',') pos.index++;
    }
    if (pos.index < json.length) pos.index++; // skip }
    return _ParseResult(map, pos.index);
  }

  static _ParseResult _parseArray(String json, _Position pos) {
    pos.index++; // skip [
    final list = <dynamic>[];
    _skipWhitespace(json, pos);
    while (pos.index < json.length && json[pos.index] != ']') {
      final result = _parseValue(json, pos);
      list.add(result.value);
      _skipWhitespace(json, pos);
      if (json[pos.index] == ',') pos.index++;
    }
    if (pos.index < json.length) pos.index++; // skip ]
    return _ParseResult(list, pos.index);
  }

  static _ParseResult _parseString(String json, _Position pos) {
    pos.index++; // skip opening "
    final buffer = StringBuffer();
    while (pos.index < json.length) {
      final c = json[pos.index];
      if (c == '"') {
        pos.index++;
        break;
      }
      if (c == '\\' && pos.index + 1 < json.length) {
        pos.index++;
        final escaped = json[pos.index];
        switch (escaped) {
          case 'n':
            buffer.write('\n');
            break;
          case 'r':
            buffer.write('\r');
            break;
          case 't':
            buffer.write('\t');
            break;
          case '\\':
            buffer.write('\\');
            break;
          case '"':
            buffer.write('"');
            break;
          default:
            buffer.write(escaped);
        }
      } else {
        buffer.write(c);
      }
      pos.index++;
    }
    return _ParseResult(buffer.toString(), pos.index);
  }

  static _ParseResult _parseNumber(String json, _Position pos) {
    final start = pos.index;
    while (pos.index < json.length &&
        (json[pos.index].contains(RegExp(r'[\d.eE+-]')))) {
      pos.index++;
    }
    final numStr = json.substring(start, pos.index);
    if (numStr.contains('.') || numStr.contains('e') || numStr.contains('E')) {
      return _ParseResult(double.parse(numStr), pos.index);
    }
    return _ParseResult(int.parse(numStr), pos.index);
  }

  static _ParseResult _parseBool(String json, _Position pos) {
    if (json.substring(pos.index).startsWith('true')) {
      pos.index += 4;
      return _ParseResult(true, pos.index);
    }
    pos.index += 5;
    return _ParseResult(false, pos.index);
  }

  static _ParseResult _parseNull(String json, _Position pos) {
    pos.index += 4;
    return _ParseResult(null, pos.index);
  }

  static void _skipWhitespace(String json, _Position pos) {
    while (pos.index < json.length &&
        (json[pos.index] == ' ' ||
            json[pos.index] == '\n' ||
            json[pos.index] == '\r' ||
            json[pos.index] == '\t')) {
      pos.index++;
    }
  }
}

class _Position {
  _Position(this.index);
  int index;
}

class _ParseResult {
  _ParseResult(this.value, this.endIndex);
  final dynamic value;
  final int endIndex;
}
