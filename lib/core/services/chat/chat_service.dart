import '../subagent/delegation.dart';
import '../../../utils/inline_image_file.dart' show clearStaleImageStages;
import '../../database/media_repository.dart';
import '../../../utils/kelivo_file_uri.dart';
import '../../../features/chat/models/conversation_find_candidate.dart';
import '../../../features/chat/services/conversation_find_worker.dart';
import '../../models/carried_original.dart';
import '../../../shared/markdown/markdown_image_sources.dart';
import '../api/request_image_context.dart';
import '../../../features/chat/utils/thinking_tag_parser.dart';
import '../../../features/intelligent_ui/host/ui_source_map.dart';
import '../../models/compression_config.dart';
import '../../models/image_context.dart';
import '../../utils/chat_image_result.dart';
import '../../utils/conversation_fork_title.dart';
import '../../models/quote_ref.dart';
import '../../../features/intelligent_ui/host/ui_context_submission.dart';
import '../../../features/intelligent_ui/models/ui_context_attachment.dart';
import 'package:Kelivo/core/models/tool_permission_mode.dart';
import '../../models/composer_draft.dart';
import '../../../features/intelligent_ui/storage/ui_state_transfer.dart';
import '../../../features/intelligent_ui/runtime/ui_surface_state.dart';
import '../../database/composer_draft_store.dart';
import '../../models/conversation_prompt_settings.dart';
import '../world_book_activation.dart';
import '../../../utils/utf16_safe_cut.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../database/app_database.dart';
import '../../database/business_data.dart';
import '../../database/business_repository.dart';
import '../../database/business_settings_router.dart';
import '../../database/chat_database_gateway.dart';
import '../../database/chat_database_repository.dart';
import '../../database/usage_ledger_repository.dart';
import '../../database/message_search_index.dart';
import '../backup/backup_cancel_token.dart';
import '../backup/backup_isolate_runner.dart';
import '../backup/backup_task_progress.dart';
import '../../database/generation_run.dart';
import '../../models/chat_message.dart';
import '../../models/message_version_selection.dart';
import '../../models/context_operation.dart';
import '../../models/context_operation_summary.dart';
import '../../models/compress_context_options.dart';
import 'context_compression_service.dart';
import '../memory/memory_block_builder.dart';
import '../memory/memory_profile_history.dart';
import '../logging/log_payload_elider.dart';
import '../../../utils/mcp_structured_image.dart';
import '../api/providers/claude/claude_container.dart';
import '../api/providers/claude/claude_history.dart';
import '../api/providers/claude/claude_thinking_recovery.dart';
import '../api/providers/google_gemini.dart';
import '../api/providers/openai/responses_history.dart';
import '../../models/message_part.dart';
import '../../models/conversation.dart';
import '../../models/conversation_mcp_settings.dart';
import '../../models/workspace_binding.dart';
import '../../../utils/sandbox_path_resolver.dart';
import '../../../utils/app_directories.dart';
import '../mcp/mcp_image_snapshot.dart';
import '../storage/storage_attachment_usage.dart';
import '../storage/attachment_file_lock.dart';
import '../workspace/workspace_session_sync.dart'
    show deleteSessionAttachmentCopies;

part 'chat_context_operations.dart';
part 'chat_archive.dart';
part 'chat_image_context.dart';
part 'chat_compression_settings.dart';

final class LoadedTimelineSlot {
  const LoadedTimelineSlot({required this.identity, required this.message});

  final ActiveTimelineSlot identity;
  final ChatMessage message;
}

final class LoadedTimelinePage {
  LoadedTimelinePage({
    required this.conversationId,
    required this.stateRevision,
    required this.contextStartRevisionId,
    required List<LoadedTimelineSlot> slots,
    required this.hasMoreBefore,
    required this.hasMoreAfter,
    required this.totalSlotCount,
  }) : slots = List.unmodifiable(slots);

  final String conversationId;

  /// Message history revision captured with the page's message snapshots.
  final int stateRevision;
  final String? contextStartRevisionId;
  final List<LoadedTimelineSlot> slots;
  final bool hasMoreBefore;
  final bool hasMoreAfter;
  final int totalSlotCount;

  String? get beforeRevisionId => hasMoreBefore && slots.isNotEmpty
      ? slots.first.identity.revisionId
      : null;
  String? get afterRevisionId =>
      hasMoreAfter && slots.isNotEmpty ? slots.last.identity.revisionId : null;
}

typedef AssetContentHash = Future<String> Function(File file);
typedef GenUiSnapshotReader =
    Iterable<UiSurfaceSnapshot> Function(List<ChatMessage> messages);

class ChatService extends ChangeNotifier {
  ChatService({
    ChatDatabaseGateway? databaseGateway,
    ChatDatabaseRepository? existingRepository,
    this.safeLaunch = false,
    AssetContentHash? assetContentHash,
  }) : _databaseGateway = databaseGateway ?? ChatDatabaseGateway.instance,
       // Public injection name intentionally omits the private-field prefix.
       // ignore: prefer_initializing_formals
       _existingRepository = existingRepository,
       _assetContentHash = assetContentHash ?? _hashAssetFile;

  static const int defaultInitialMessageMin = 2;
  static const int defaultInitialMessageMax = 240;
  static const int defaultTimelineInitialSlots = 40;
  static const int defaultInitialTextBudget = 20000;
  static const int defaultHistoryPageSize = 20;
  static const int defaultLoadedWindowMax = 360;
  static const int _messageCacheMaxEntries = 720;
  static const int _messageCacheMaxBytes = 8 * 1024 * 1024;

  // Kill switch for the loadTimelinePage in-memory fast path; set to false to
  // force the database path everywhere.
  static bool timelineCacheFastPathEnabled = true;
  static const int _assetReferenceBackfillVersion = 2;
  static const int _imageContentHashCacheMaxEntries = 256;

  late ChatDatabaseRepository _repo;
  final _navigationReadScope = Object();

  /// Only the initial presentation reads use the independent WAL connection.
  /// Concurrent generation and mutations retain their normal write connection.
  Future<T> readForNavigation<T>(Future<T> Function() read) =>
      runZoned(read, zoneValues: {_navigationReadScope: true});

  ChatDatabaseRepository get _timelineRepository =>
      Zone.current[_navigationReadScope] == true ? _repo.timelineReader : _repo;

  late File _databaseFile;
  final ChatDatabaseGateway _databaseGateway;
  final bool safeLaunch;
  final ChatDatabaseRepository? _existingRepository;
  final AssetContentHash _assetContentHash;
  ChatDatabaseLease? _databaseLease;
  Future<void>? _assetReferenceMaintenanceFuture;
  Future<void>? _postStartupAssetMaintenanceFuture;
  Future<void>? _dueAssetCheck;
  Object? _queuedAssetMaintenance;
  Future<void>? _activeAssetMaintenance;
  bool _closing = false;
  Timer? _archiveTimer;
  Future<void>? _archiveCleanup;
  int _archiveRetentionDays = 0;
  String? _currentConversationId;
  final Map<String, List<ChatMessage>> _messagesCache = {};
  final _removedAttachmentRevisions = StreamController<Set<String>>.broadcast(
    sync: true,
  );
  Stream<Set<String>> get removedAttachmentRevisions =>
      _removedAttachmentRevisions.stream;
  final _genUiSnapshotReaders = <GenUiSnapshotReader>{};

  void Function() registerGenUiSnapshotReader(GenUiSnapshotReader reader) {
    _genUiSnapshotReaders.add(reader);
    return () => _genUiSnapshotReaders.remove(reader);
  }

  /// Freeze accepted values synchronously for explicit copy/speech actions.
  /// Owners register for their lifetime; leaving a viewport does not discard
  /// state and unrelated conversations are never used as an implicit source.
  List<UiSurfaceSnapshot> captureGenUiSnapshots(List<ChatMessage> messages) => [
    for (final reader in List.of(_genUiSnapshotReaders)) ...reader(messages),
  ];

  Future<Map<String, UiRevisionTransfer>> _captureGenUiCopies(
    List<ChatMessage> messages,
  ) async {
    final temporary = <String, ChatMessage>{};
    for (final message in messages) {
      if (!_temporaryConversationIds.contains(message.conversationId)) continue;
      final cached = _messagesCache[message.conversationId]
          ?.where((m) => m.id == message.id)
          .firstOrNull;
      if (cached != null) temporary[cached.id] = cached;
    }
    final snapshots = [
      for (final reader in List.of(_genUiSnapshotReaders))
        ...reader(temporary.values.toList()),
    ];
    final frozen = {
      for (final message in temporary.values)
        message.id: UiRevisionTransfer.temporary(message, snapshots),
    };
    final copies = await _repo.captureGenUiTransfer(messages.map((m) => m.id));
    copies.addAll(frozen);
    return copies;
  }

  final Map<String, Conversation> _conversationsCache = {};
  final Set<String> _unpublishedForks = {};
  final Map<String, List<ContextOperation>> _contextOperations = {};
  final Map<String, int> _contextStartIndices = {};
  final Map<String, int> _contextStateVersions = {};
  ContextCompressionService? _contextCompression;
  ContextCompressionService get contextCompression {
    _contextCompression ??= ContextCompressionService(this)
      ..addListener(notifyListeners);
    return _contextCompression!;
  }

  final Map<String, Conversation> _draftConversations = {};

  // Message writes publish a captured conversation after awaiting the writer.
  // Order MCP edits with that publication so an older snapshot cannot undo them.
  final Map<String, Future<void>> _conversationPublications = {};

  Future<T> _withTemporaryAttachmentLock<T>(
    String id,
    Future<T> Function() action,
  ) => _temporaryConversationIds.contains(id) || _isTemporaryMessageId(id)
      ? AttachmentFileLock.synchronized(action)
      : action();

  Future<T> _serializeConversationPublication<T>(
    String conversationId,
    Future<T> Function() action,
  ) {
    final previous =
        _conversationPublications[conversationId] ?? Future<void>.value();
    final result = previous.then(
      (_) => _withTemporaryAttachmentLock(conversationId, action),
    );
    late final Future<void> tail;
    tail = result
        .then<void>((_) {}, onError: (Object _, StackTrace __) {})
        .whenComplete(() {
          if (identical(_conversationPublications[conversationId], tail)) {
            _conversationPublications.remove(conversationId);
          }
        });
    _conversationPublications[conversationId] = tail;
    return result;
  }

  final Set<String> _temporaryConversationIds = <String>{};
  bool _hadTemporaryConversations = false;

  @override
  void notifyListeners() {
    final temporary = _temporaryConversationIds.isNotEmpty;
    if (temporary || _hadTemporaryConversations) {
      AttachmentFileLock.notifyTransientChanged();
    }
    _hadTemporaryConversations = temporary;
    super.notifyListeners();
  }

  // Evicting these ids could reopen persistence races with background work.
  final Set<String> _discardedTemporaryConversationIds = <String>{};
  final Set<String> _discardedTemporaryMessageIds = <String>{};
  final Map<String, List<Map<String, dynamic>>> _temporaryToolEvents =
      <String, List<Map<String, dynamic>>>{};
  final Map<String, List<Map<String, dynamic>>> _toolEventsCache = {};

  /// Provider artifacts keyed by revision id, then kind; loaded and evicted
  /// with the message caches, so [_providerArtifactKinds] lists what is worth
  /// loading.
  static const Set<String> _providerArtifactKinds = {
    claudeContainerArtifactKind,
    claudeTurnArtifactKind,
    claudeThinkingRecoveryArtifactKind,
    geminiThoughtSignatureArtifactKind,
    responsesTurnArtifactKind,
  };
  final Map<String, Map<String, String>> _providerArtifactsCache = {};

  /// The per-message caches are loaded and dropped together.
  void _evictMessageCaches(String messageId) {
    _toolEventsCache.remove(messageId);
    _providerArtifactsCache.remove(messageId);
  }

  final Map<String, Map<String, String>> _temporaryProviderArtifacts = {};
  final Map<String, Map<String, int>> _firstGroupIndicesCache = {};
  final Map<String, int> _messageCounts = {};
  // Invariant: a key is either absent or holds the complete authoritative
  // message-ID order. Never store a partial / half-filled skeleton.
  final Map<String, List<String>> _messageOrderIds = {};

  // OCR identity memo: avoids re-reading image bytes on every send. Validated
  // by length + mtime so a replaced file is re-hashed; the asset registry's
  // path→hash rows stay untrusted (a path may point at different historical
  // assets after content replacement).
  final Map<String, ({int length, int mtimeMs, String hash})>
  _imageContentHashCache = {};

  int _timelineFastPathHitCount = 0;

  @visibleForTesting
  int get debugTimelineFastPathHitCount => _timelineFastPathHitCount;

  /// Whether `_messageOrderIds` currently holds a complete skeleton entry.
  @visibleForTesting
  bool debugHasMessageOrderSkeleton(String conversationId) =>
      _messageOrderIds.containsKey(conversationId);

  /// Length of the cached order skeleton, or null when absent.
  @visibleForTesting
  int? debugMessageOrderSkeletonLength(String conversationId) =>
      _messageOrderIds[conversationId]?.length;

  /// Test-only: prime message cache / count / order without private-field access.
  @visibleForTesting
  void debugPrimeMessageCountState(
    String conversationId, {
    List<ChatMessage>? cachedMessages,
    int? messageCount,
    List<String>? orderIds,
    bool clearCounts = false,
  }) {
    if (cachedMessages != null) {
      _messagesCache[conversationId] = List<ChatMessage>.of(cachedMessages);
    }
    if (clearCounts) {
      _messageCounts.remove(conversationId);
      _messageOrderIds.remove(conversationId);
    }
    if (messageCount != null) {
      _messageCounts[conversationId] = messageCount;
    }
    if (orderIds != null) {
      _messageOrderIds[conversationId] = List<String>.of(orderIds);
    }
  }

  // Localized default title for new conversations; set by UI on startup.
  String _defaultConversationTitle = 'New Chat';

  /// Optional extras merged into brand-new conversations (not restores).
  Map<String, dynamic> Function(String? assistantId)? newConversationExtras;

  Map<String, dynamic> _extrasForNewConversation(String? assistantId) {
    final extras = newConversationExtras?.call(assistantId);
    if (extras == null || extras.isEmpty) {
      return const <String, dynamic>{};
    }
    return ToolPermissionMode.withoutGrant(extras);
  }

  Future<void> _copyConversationSettingsFrom(
    String conversationId,
    Map<String, dynamic> sourceExtras,
  ) {
    return updateConversationExtras(conversationId, (_) {
      final source = WorkspaceBinding.fromExtras(sourceExtras);
      return ConversationPromptSettings.fromExtras(sourceExtras).applyTo(
        WorkspaceBinding(
          workspaceId: source.workspaceId,
          cwd: source.cwd,
        ).applyTo({
          if (sourceExtras.containsKey(WorldBookActivation.extrasKey))
            WorldBookActivation.extrasKey:
                sourceExtras[WorldBookActivation.extrasKey],
        }),
      );
    });
  }

  void setDefaultConversationTitle(String title) {
    if (title.trim().isEmpty) return;
    _defaultConversationTitle = title.trim();
  }

  bool _initialized = false;
  ComposerDraftStore? get composerDrafts =>
      _initialized ? _repo.composerDrafts : null;
  Future<void>? _initFuture;
  bool get initialized => _initialized;

  /// Underlying typed repository when ready (after [init], or the injected
  /// [existingRepository] before init). Null for uninitialized services.
  ChatDatabaseRepository? get chatRepositoryOrNull {
    if (_initialized) return _repo;
    return _existingRepository;
  }

  // Bumped only when sidebar list semantics change (conversation add/remove,
  // rename, pin, ordering via updatedAt, assistant/MCP association). Message
  // content and streaming updates must not bump it.
  int _conversationListRevision = 0;
  int get conversationListRevision => _conversationListRevision;

  List<Conversation>? _sortedConversationsCache;
  int _sortedConversationsCacheRevision = -1;

  void _bumpConversationListRevision() {
    _conversationListRevision++;
  }

  void _notifyContextChanged(String id) {
    final operationsWereCurrent =
        _contextStateVersions[id] == contextRevision(id);
    _bumpContextRevision(id);
    if (operationsWereCurrent) _contextStateVersions[id] = contextRevision(id);
    notifyListeners();
  }

  final Map<String, int> _compressionHistoryRevisions = {};
  final Map<String, ValueNotifier<int>> _compressionHistoryRevisionNotifiers =
      {};

  /// Includes completed output changes, without invalidating the exact usage
  /// anchor for the request whose input context revision is unchanged.
  int compressionHistoryRevision(String id) =>
      _compressionHistoryRevisions[id] ?? 0;

  ValueListenable<int> compressionHistoryRevisionListenable(String id) =>
      _compressionHistoryRevisionNotifiers.putIfAbsent(
        id,
        () => ValueNotifier(compressionHistoryRevision(id)),
      );

  void _bumpCompressionHistoryRevision(String id) {
    if (_compressionHistoryCache?.id == id) _compressionHistoryCache = null;
    final revision = compressionHistoryRevision(id) + 1;
    _compressionHistoryRevisions[id] = revision;
    _compressionHistoryRevisionNotifiers[id]?.value = revision;
  }

  int _contextPreviewEpoch = 0;
  ({String id, int revision, Future<CompressionHistory> value})?
  _compressionHistoryCache;
  ({String id, int revision, int limit, Future<ContextMessageCounts> value})?
  _contextCountsCache;

  void _resetContextPreviewCaches({bool notify = false}) {
    final ids = {
      ..._contextRevisions.keys,
      ..._contextRevisionNotifiers.keys,
      ..._compressionHistoryRevisions.keys,
      ..._compressionHistoryRevisionNotifiers.keys,
      if (_compressionHistoryCache != null) _compressionHistoryCache!.id,
      if (_contextCountsCache != null) _contextCountsCache!.id,
    };
    _contextPreviewEpoch++;
    _compressionHistoryCache = null;
    _contextCountsCache = null;
    if (notify) {
      for (final id in ids) {
        final revision = contextRevision(id) + 1;
        _contextRevisions[id] = revision;
        _contextRevisionNotifiers[id]?.value = revision;
        _bumpCompressionHistoryRevision(id);
      }
    }
  }

  final Map<String, int> _contextRevisions = {};
  final Map<String, ValueNotifier<int>> _contextRevisionNotifiers = {};

  int contextRevision(String conversationId) =>
      _contextRevisions[conversationId] ?? 0;

  ValueListenable<int> contextRevisionListenable(String conversationId) {
    return _contextRevisionNotifiers.putIfAbsent(
      conversationId,
      () => ValueNotifier<int>(contextRevision(conversationId)),
    );
  }

  final compressionSettingsRevision = ValueNotifier<int>(0);
  final _temporaryCompressionSettings = <String, Map<String, dynamic>>{};
  final _temporaryImageSettings = <String, ImageContextSettings>{};

  void _bumpContextRevision(String conversationId) {
    if (_initialized && !_temporaryConversationIds.contains(conversationId)) {
      final draftSeed =
          _draftConversations[conversationId] ??
          _conversationsCache[conversationId];
      if (draftSeed != null) _repo.composerDrafts.updateSeed(draftSeed);
    }
    if (conversationId.isEmpty) return;
    if (_compressionHistoryCache?.id == conversationId) {
      _compressionHistoryCache = null;
    }
    if (_contextCountsCache?.id == conversationId) _contextCountsCache = null;
    final next = contextRevision(conversationId) + 1;
    _contextRevisions[conversationId] = next;
    final notifier = _contextRevisionNotifiers[conversationId];
    if (notifier != null) notifier.value = next;
    _bumpCompressionHistoryRevision(conversationId);
  }

  void _forgetContextRevision(String conversationId) {
    if (_compressionHistoryCache?.id == conversationId) {
      _compressionHistoryCache = null;
    }
    if (_contextCountsCache?.id == conversationId) _contextCountsCache = null;
    _compressionHistoryRevisions.remove(conversationId);
    _compressionHistoryRevisionNotifiers.remove(conversationId)?.dispose();
    _contextOperations.remove(conversationId);
    _contextStartIndices.remove(conversationId);
    _contextStateVersions.remove(conversationId);
    _contextRevisions.remove(conversationId);
    final notifier = _contextRevisionNotifiers.remove(conversationId);
    notifier?.dispose();
  }

  bool _shouldBumpContextRevision({
    String? content,
    List<MessagePart>? parts,
    String? reasoningText,
    String? reasoningSegmentsJson,
  }) {
    return content != null ||
        parts != null ||
        reasoningText != null ||
        reasoningSegmentsJson != null;
  }

  String? get currentConversationId => _currentConversationId;

  bool isTemporaryConversation(String? id) {
    return id != null &&
        (_temporaryConversationIds.contains(id) ||
            _discardedTemporaryConversationIds.contains(id));
  }

  Future<void> init() {
    if (_initialized) return Future<void>.value();
    final inFlight = _initFuture;
    if (inFlight != null) return inFlight;
    _closing = false;
    final initialization = _initialize();
    _initFuture = initialization;
    return initialization.whenComplete(() {
      if (identical(_initFuture, initialization)) _initFuture = null;
    });
  }

  Future<void> _initialize() async {
    final appDataDir = await AppDirectories.getAppDataDirectory();
    if (!await appDataDir.exists()) {
      await appDataDir.create(recursive: true);
    }
    _databaseFile = File(p.join(appDataDir.path, AppDatabase.databaseFileName));
    final existingRepository = _existingRepository;
    final ChatDatabaseLease? lease;
    if (existingRepository == null) {
      lease = await _databaseGateway.acquire(_databaseFile);
      _databaseLease = lease;
      _repo = lease.repository;
    } else {
      lease = null;
      _repo = existingRepository;
    }
    try {
      // Versioned and transactional: normal launches return before scanning rows.
      await _migrateSandboxPaths();
      await _loadConversationsCache();

      // Reset any stale isStreaming flags left over from a previous app crash or
      // force-quit. After a fresh launch no message can be actively streaming.
      await _resetStaleStreamingFlags();

      await _repo.composerDrafts.initialize();
      _archiveRetentionDays = await _readArchiveRetention();
      _repo.composerDrafts.addListener(notifyListeners);
      _initialized = true;
      await contextCompression.restore();
      AttachmentFileLock.registerTransientOwner(
        this,
        capture: _captureTemporaryReferences,
        active: () => hasTransientGeneration,
        sessionIds: () => _draftConversations.keys,
      );
      notifyListeners();
      if (safeLaunch) return;
      _scheduleArchiveCleanup();
      late final Future<void> postStartupMaintenance;
      postStartupMaintenance =
          _runAssetReferenceMaintenance(
                await AppDirectories.getContentDirectory(),
              )
              .then((_) => runAssetMaintenance())
              .catchError((Object error) {
                debugPrint('Post-startup asset maintenance failed: $error');
              })
              .whenComplete(() {
                if (identical(
                  _postStartupAssetMaintenanceFuture,
                  postStartupMaintenance,
                )) {
                  _postStartupAssetMaintenanceFuture = null;
                }
              });
      _postStartupAssetMaintenanceFuture = postStartupMaintenance;
      unawaited(postStartupMaintenance);
    } catch (_) {
      _databaseLease = null;
      await lease?.release();
      rethrow;
    }
  }

  Future<void> close() async {
    _closing = true;
    _archiveTimer?.cancel();
    _archiveTimer = null;
    // A backup may hold the file lock through exit. Startup retries queued GC.
    _queuedAssetMaintenance = null;
    final initialization = _initFuture;
    if (initialization != null) {
      try {
        await initialization;
      } catch (_) {
        return;
      }
    }
    if (!_initialized) return;
    final postStartupMaintenance = _postStartupAssetMaintenanceFuture;
    await _contextCompression?.cancelAll(interrupted: true);
    if (postStartupMaintenance != null) {
      try {
        await postStartupMaintenance;
      } catch (_) {}
    }
    await _archiveCleanup;
    await _dueAssetCheck;
    await _activeAssetMaintenance;
    final assetMaintenance = _assetReferenceMaintenanceFuture;
    if (assetMaintenance != null) {
      try {
        await assetMaintenance;
      } catch (_) {}
    }
    await _repo.composerDrafts.flush();
    await _repo.genUiStates.flush();
    _repo.composerDrafts.removeListener(notifyListeners);
    _initialized = false;
    AttachmentFileLock.unregisterTransientOwner(this);
    for (final id in {
      ..._contextRevisionNotifiers.keys,
      ..._compressionHistoryRevisionNotifiers.keys,
    }) {
      _forgetContextRevision(id);
    }
    _contextRevisions.clear();
    _compressionHistoryRevisions.clear();
    _resetContextPreviewCaches();
    final lease = _databaseLease;
    _databaseLease = null;
    await lease?.release();
  }

  @override
  void dispose() {
    compressionSettingsRevision.dispose();
    _removedAttachmentRevisions.close();
    _contextCompression?.removeListener(notifyListeners);
    _contextCompression?.dispose();
    // A final save can still finish (or report a storage error) after this
    // notifier has been disposed. Detach before the asynchronous close.
    if (_initialized) _repo.composerDrafts.removeListener(notifyListeners);
    if (_initialized || _initFuture != null) {
      unawaited(
        close().catchError((Object error) {
          debugPrint('Chat service close failed: ${error.runtimeType}');
        }),
      );
    }
    super.dispose();
  }

  void _clearPersistedMessageCache() {
    _messagesCache.removeWhere(
      (conversationId, _) =>
          !_temporaryConversationIds.contains(conversationId),
    );
  }

  Future<void> _loadConversationsCache() async {
    _contextOperations.clear();
    _contextStartIndices.clear();
    _contextStateVersions.clear();
    final conversations = await _repo.getAllConversationSummaries();
    _toolEventsCache.clear();
    _providerArtifactsCache.clear();
    _messageOrderIds.clear();
    _firstGroupIndicesCache.clear();
    // Drop stale counts on reload; do not re-fill via full-DB aggregation.
    // Counts are resolved lazily on read/write paths that need them.
    _messageCounts.clear();
    _conversationsCache
      ..clear()
      ..addEntries(
        conversations.map(
          (conversation) => MapEntry(conversation.id, conversation),
        ),
      );
    _invalidateSubtaskIndex();
    _resetContextPreviewCaches(notify: true);
    _bumpConversationListRevision();
    if (_initialized) _scheduleArchiveCleanup();
  }

  /// Returns a known in-memory count, or resolves once via the per-conversation
  /// index and caches it. Never returns the unknown sentinel (-1).
  ///
  /// Temporary/draft conversations use in-memory message length and do not hit
  /// DB. Persisted unknowns query only [_repo.getMessageCount] for that id;
  /// never [ChatDatabaseRepository.getMessageCountsByConversation].
  Future<int> resolveMessageCount(String conversationId) async {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return _messagesCache[conversationId]?.length ?? 0;
    }
    final cached = getMessageCount(conversationId);
    if (cached >= 0) return cached;
    final revision = _contextRevisions[conversationId] ?? 0;
    final count = await _timelineRepository.getMessageCount(conversationId);
    if (getConversation(conversationId) == null) return count;
    if ((_contextRevisions[conversationId] ?? 0) != revision) {
      return resolveMessageCount(conversationId);
    }
    return _messageCounts.putIfAbsent(conversationId, () => count);
  }

  Future<int> _resolveMessageCount(String conversationId) =>
      resolveMessageCount(conversationId);

  Future<List<String>> _loadMessageOrder(String conversationId) async {
    final cached = _messageOrderIds[conversationId];
    if (cached != null) return cached;
    final revision = _contextRevisions[conversationId] ?? 0;
    final ids = (await _repo.getMessageIds(
      conversationId,
    )).toList(growable: true);
    if ((_contextRevisions[conversationId] ?? 0) != revision) {
      return _loadMessageOrder(conversationId);
    }
    // Presence means complete & authoritative. A concurrent writer may have
    // installed a full skeleton (and appended newer ids) while getMessageIds
    // was in flight — never clobber that with a potentially stale snapshot.
    final raced = _messageOrderIds[conversationId];
    if (raced != null) return raced;
    _messageOrderIds[conversationId] = ids;
    _messageCounts[conversationId] = ids.length;
    return ids;
  }

  Future<List<ChatMessage>> loadActiveTimelineMessages(
    String conversationId,
  ) async {
    if (!_initialized) return const <ChatMessage>[];
    await loadContextOperations(conversationId);
    if (_temporaryConversationIds.contains(conversationId)) {
      return List<ChatMessage>.of(
        _messagesCache[conversationId] ?? const <ChatMessage>[],
      );
    }
    final probe = await _repo.loadLinearMessageWindow(
      conversationId: conversationId,
      fromStart: true,
      limit: 1,
    );
    if (probe.totalSlotCount == 0) return const <ChatMessage>[];
    final timeline = await _repo.loadLinearMessageWindow(
      conversationId: conversationId,
      fromStart: true,
      limit: probe.totalSlotCount,
    );
    final revisionIds = timeline.slots
        .map((slot) => slot.revisionId)
        .toList(growable: false);
    final messages = await _repo.getMessagesByIds(revisionIds);
    final byId = {for (final message in messages) message.id: message};
    return List<ChatMessage>.unmodifiable([
      for (final revisionId in revisionIds)
        if (byId[revisionId] != null) byId[revisionId]!,
    ]);
  }

  Future<LoadedTimelinePage?> loadTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    bool fromStart = false,
    int limit = 40,
  }) async {
    if (limit <= 0 || getConversation(conversationId) == null) return null;
    await loadContextOperations(conversationId);
    if (_temporaryConversationIds.contains(conversationId)) {
      return _loadTemporaryTimelinePage(
        conversationId,
        beforeRevisionId: beforeRevisionId,
        afterRevisionId: afterRevisionId,
        aroundRevisionId: aroundRevisionId,
        fromStart: fromStart,
        limit: limit,
      );
    }
    // A cold prefetch must also know whether its bounded cache is complete.
    // The maintained index resolves this once without scanning message rows.
    final revision = compressionHistoryRevision(conversationId);
    bool isCurrent() =>
        getConversation(conversationId) != null &&
        compressionHistoryRevision(conversationId) == revision;
    Future<LoadedTimelinePage?> reload() => loadTimelinePage(
      conversationId,
      beforeRevisionId: beforeRevisionId,
      afterRevisionId: afterRevisionId,
      aroundRevisionId: aroundRevisionId,
      fromStart: fromStart,
      limit: limit,
    );
    await _resolveMessageCount(conversationId);
    if (!isCurrent()) return reload();
    if (timelineCacheFastPathEnabled &&
        !fromStart &&
        beforeRevisionId == null &&
        afterRevisionId == null &&
        aroundRevisionId == null) {
      final cachedPage = _tryLoadCachedTailPage(conversationId, limit: limit);
      if (cachedPage != null) {
        _timelineFastPathHitCount += 1;
        _debugVerifyCachedTailPage(cachedPage, limit: limit);
        return cachedPage;
      }
    }
    final (page, messages) = await _timelineRepository.loadTimelineMessages(
      conversationId: conversationId,
      beforeRevisionId: beforeRevisionId,
      afterRevisionId: afterRevisionId,
      aroundRevisionId: aroundRevisionId,
      fromStart: fromStart,
      limit: limit,
    );
    if (!isCurrent()) return reload();
    final byId = {for (final message in messages) message.id: message};
    String? parentRevisionId;
    final loadedSlots = <LoadedTimelineSlot>[];
    for (final slot in page.slots) {
      final message = byId[slot.revisionId];
      if (message == null) continue;
      loadedSlots.add(
        LoadedTimelineSlot(
          identity: ActiveTimelineSlot(
            slotId: slot.groupId,
            revisionId: slot.revisionId,
            parentRevisionId: parentRevisionId,
            role: message.role,
            createdAt: message.timestamp,
            updatedAt: message.timestamp,
            finalizedAt: message.isStreaming ? null : message.timestamp,
            versionCount: slot.versionCount,
            logicalIndex: slot.logicalIndex,
          ),
          message: message,
        ),
      );
      parentRevisionId = message.id;
    }
    if (loadedSlots.length != page.slots.length) {
      throw StateError('timeline_selected_revision_shadow_missing');
    }
    // Publish the bodies and artifacts together against the same history
    // revision. The queries above cover only the requested page.
    await _cacheMessageArtifacts(
      messages,
      beforePublish: () {
        if (!isCurrent()) return false;
        _mergeCachedMessages(conversationId, messages);
        return true;
      },
    );
    // A generation can finish while loading this page, as can a selection or
    // structural change. Retry so the page reflects the latest message history.
    if (!isCurrent()) return reload();
    return LoadedTimelinePage(
      conversationId: conversationId,
      stateRevision: revision,
      contextStartRevisionId: null,
      slots: loadedSlots,
      hasMoreBefore: page.hasMoreBefore,
      hasMoreAfter: page.hasMoreAfter,
      totalSlotCount: page.totalSlotCount,
    );
  }

  bool isTimelinePageCurrent(LoadedTimelinePage page) =>
      page.stateRevision == compressionHistoryRevision(page.conversationId);

  LoadedTimelinePage? _loadTemporaryTimelinePage(
    String conversationId, {
    String? beforeRevisionId,
    String? afterRevisionId,
    String? aroundRevisionId,
    required bool fromStart,
    required int limit,
  }) {
    final cursorCount = <String?>[
      beforeRevisionId,
      afterRevisionId,
      aroundRevisionId,
    ].where((cursor) => cursor != null).length;
    if (cursorCount > 1 || (fromStart && cursorCount != 0)) {
      throw ArgumentError('Only one timeline cursor may be supplied.');
    }
    final conversation = _draftConversations[conversationId];
    if (conversation == null) return null;
    final allMessages = _messagesCache[conversationId] ?? const <ChatMessage>[];
    final cursorId = aroundRevisionId ?? beforeRevisionId ?? afterRevisionId;
    String? cursorGroupId;
    final groups = <String, List<ChatMessage>>{};
    for (final message in allMessages) {
      final groupId = message.groupId ?? message.id;
      groups.putIfAbsent(groupId, () => []).add(message);
      if (message.id == cursorId) cursorGroupId = groupId;
    }
    final activeMessages = <ChatMessage>[];
    final versionCounts = <String, int>{};
    var cursorIndex = -1;
    for (final entry in groups.entries) {
      // Like persisted windows, any revision can identify the logical slot,
      // including the revision that was selected before a version switch.
      if (entry.key == cursorGroupId) cursorIndex = activeMessages.length;
      final revisions = entry.value;
      versionCounts[entry.key] = revisions.length;
      final selection = conversation.versionSelections[entry.key];
      ChatMessage? selected;
      if (selection != null) {
        for (final revision in revisions) {
          if (revision.version == selection) {
            selected = revision;
            break;
          }
        }
      }
      activeMessages.add(selected ?? revisions.last);
    }

    var start = 0;
    var end = activeMessages.length;
    if (fromStart) {
      end = limit.clamp(0, activeMessages.length).toInt();
    } else if (aroundRevisionId != null) {
      if (cursorIndex < 0) return null;
      start = (cursorIndex - (limit ~/ 2))
          .clamp(0, activeMessages.length)
          .toInt();
      end = (start + limit).clamp(start, activeMessages.length).toInt();
      start = (end - limit).clamp(0, end).toInt();
    } else if (beforeRevisionId != null) {
      end = cursorIndex;
      if (end < 0) return null;
      start = (end - limit).clamp(0, end).toInt();
    } else if (afterRevisionId != null) {
      if (cursorIndex < 0) return null;
      start = cursorIndex + 1;
      end = (start + limit).clamp(start, activeMessages.length).toInt();
    } else {
      start = (activeMessages.length - limit)
          .clamp(0, activeMessages.length)
          .toInt();
    }

    String? parentRevisionId = start == 0 ? null : activeMessages[start - 1].id;
    final slots = <LoadedTimelineSlot>[];
    for (var index = start; index < end; index++) {
      final message = activeMessages[index];
      final groupId = message.groupId ?? message.id;
      slots.add(
        LoadedTimelineSlot(
          identity: ActiveTimelineSlot(
            slotId: groupId,
            revisionId: message.id,
            parentRevisionId: parentRevisionId,
            role: message.role,
            createdAt: message.timestamp,
            updatedAt: message.timestamp,
            finalizedAt: message.isStreaming ? null : message.timestamp,
            versionCount: versionCounts[groupId] ?? 1,
            logicalIndex: index,
          ),
          message: message,
        ),
      );
      parentRevisionId = message.id;
    }
    return LoadedTimelinePage(
      conversationId: conversationId,
      stateRevision: compressionHistoryRevision(conversationId),
      contextStartRevisionId: null,
      slots: slots,
      hasMoreBefore: start > 0,
      hasMoreAfter: end < activeMessages.length,
      totalSlotCount: activeMessages.length,
    );
  }

  // In-memory tail window for loadTimelinePage. Conservative by contract:
  // anything that cannot be decided exactly from the cache returns null so the
  // caller falls back to the database.
  LoadedTimelinePage? _tryLoadCachedTailPage(
    String conversationId, {
    required int limit,
  }) {
    final order = _messageOrderIds[conversationId];
    if (order == null) return null;
    final conversation = _conversationsCache[conversationId];
    if (conversation == null) return null;
    final cached = _messagesCache[conversationId];
    if (cached == null) return null;
    final byId = <String, ChatMessage>{
      for (final message in cached) message.id: message,
    };
    // Group membership, version counts, and the total slot count are only
    // exact when every skeleton id resolves to a cached message.
    final groups = <String, List<ChatMessage>>{};
    final groupOrder = <String>[];
    for (final id in order) {
      final message = byId[id];
      if (message == null) return null;
      final groupId = message.groupId ?? message.id;
      final revisions = groups[groupId];
      if (revisions == null) {
        groups[groupId] = <ChatMessage>[message];
        groupOrder.add(groupId);
      } else {
        revisions.add(message);
      }
    }
    final selections = conversation.versionSelections;
    final selected = <ChatMessage>[];
    for (final groupId in groupOrder) {
      selected.add(
        _selectTimelineRevision(groups[groupId]!, selections[groupId]),
      );
    }
    final totalSlots = groupOrder.length;
    final start = totalSlots > limit ? totalSlots - limit : 0;
    String? parentRevisionId;
    final loadedSlots = <LoadedTimelineSlot>[];
    for (var index = start; index < totalSlots; index++) {
      final message = selected[index];
      loadedSlots.add(
        LoadedTimelineSlot(
          identity: ActiveTimelineSlot(
            slotId: groupOrder[index],
            revisionId: message.id,
            parentRevisionId: parentRevisionId,
            role: message.role,
            createdAt: message.timestamp,
            updatedAt: message.timestamp,
            finalizedAt: message.isStreaming ? null : message.timestamp,
            versionCount: groups[groupOrder[index]]!.length,
            logicalIndex: index,
          ),
          message: message,
        ),
      );
      parentRevisionId = message.id;
    }
    return LoadedTimelinePage(
      conversationId: conversationId,
      stateRevision: compressionHistoryRevision(conversationId),
      contextStartRevisionId: null,
      slots: loadedSlots,
      hasMoreBefore: start > 0,
      hasMoreAfter: false,
      totalSlotCount: totalSlots,
    );
  }

  // Mirrors the ranking in ChatDatabaseRepository.loadLinearMessageWindow:
  // the explicitly selected version wins, otherwise the highest version.
  // Revisions arrive in message_order, so a later entry wins version ties.
  static ChatMessage _selectTimelineRevision(
    List<ChatMessage> revisions,
    int? selectedVersion,
  ) {
    if (selectedVersion != null) {
      ChatMessage? selected;
      for (final revision in revisions) {
        if (revision.version == selectedVersion) selected = revision;
      }
      if (selected != null) return selected;
    }
    var latest = revisions.first;
    for (final revision in revisions) {
      if (revision.version >= latest.version) latest = revision;
    }
    return latest;
  }

  void _debugVerifyCachedTailPage(
    LoadedTimelinePage page, {
    required int limit,
  }) {
    if (!kDebugMode && !kProfileMode) return;
    final conversationId = page.conversationId;
    unawaited(() async {
      try {
        final window = await _timelineRepository.loadLinearMessageWindow(
          conversationId: conversationId,
          limit: limit,
        );
        // The conversation may have legitimately changed since the hit; only
        // compare when it is untouched.
        if (_conversationsCache[conversationId] == null ||
            !isTimelinePageCurrent(page)) {
          return;
        }
        String describe(
          String groupId,
          String revisionId,
          int versionCount,
          int logicalIndex,
        ) => '$groupId/$revisionId/$versionCount/$logicalIndex';
        final expected = [
          for (final slot in window.slots)
            describe(
              slot.groupId,
              slot.revisionId,
              slot.versionCount,
              slot.logicalIndex,
            ),
        ];
        final actual = [
          for (final slot in page.slots)
            describe(
              slot.identity.slotId,
              slot.identity.revisionId,
              slot.identity.versionCount,
              slot.identity.logicalIndex,
            ),
        ];
        final consistent =
            window.totalSlotCount == page.totalSlotCount &&
            window.hasMoreBefore == page.hasMoreBefore &&
            window.hasMoreAfter == page.hasMoreAfter &&
            listEquals(expected, actual);
        if (!consistent) {
          // The database result is authoritative; this indicates a fast-path
          // bug, not data the caller should act on.
          debugPrint(
            'timeline cache fast path mismatch for $conversationId; '
            'database result is authoritative',
          );
          assert(
            false,
            'timeline cache fast path mismatch for $conversationId',
          );
        }
      } catch (error) {
        debugPrint('timeline cache fast path verification failed: $error');
      }
    }());
  }

  int getContextStartIndex(String conversationId) =>
      _contextStartIndices[conversationId] ?? -1;

  Future<void> _cacheMessageArtifacts(
    Iterable<ChatMessage> messages, {
    bool Function()? beforePublish,
  }) async {
    final previous = {
      for (final message in messages) message.id: _toolEventsCache[message.id],
    };
    final ids = previous.keys;
    if (ids.isEmpty) {
      beforePublish?.call();
      return;
    }
    final artifactKinds = _providerArtifactKinds.toList();
    // Awaited as one: a query failing after the repository closed must not
    // leave the other's error unhandled.
    final (toolEvents, artifactsByKind) = await (
      _timelineRepository.getToolEventsForMessages(ids),
      Future.wait(
        artifactKinds.map(
          (kind) =>
              _timelineRepository.getProviderArtifactsForMessages(ids, kind),
        ),
      ),
    ).wait;
    if (beforePublish?.call() == false) return;

    for (final id in ids) {
      // An undo or terminal checkpoint can publish while the read is in flight.
      if (identical(previous[id], _toolEventsCache[id])) {
        final events = toolEvents[id];
        if (events == null) {
          _toolEventsCache.remove(id);
        } else {
          _toolEventsCache[id] = events;
        }
      }
      _providerArtifactsCache.remove(id);
    }
    for (var i = 0; i < artifactKinds.length; i++) {
      for (final entry in artifactsByKind[i].entries) {
        _providerArtifactsCache.putIfAbsent(
          entry.key,
          () => {},
        )[artifactKinds[i]] = entry.value;
      }
    }
    for (final message in messages) {
      message.hydrateProviderArtifacts(
        _providerArtifactsCache[message.id] ?? const {},
      );
    }
    _enforceMessageCacheLimits();
  }

  void _cacheLoadedMessages(
    String conversationId,
    Iterable<ChatMessage> messages,
  ) {
    if (_mergeCachedMessages(conversationId, messages)) {
      _enforceMessageCacheLimits();
    }
  }

  bool _mergeCachedMessages(
    String conversationId,
    Iterable<ChatMessage> messages,
  ) {
    if (_conversationForMessages(conversationId) == null) return false;
    final byId = <String, ChatMessage>{
      for (final message in _messagesCache[conversationId] ?? const [])
        message.id: message,
      for (final message in messages) message.id: message,
    };
    // Without the order skeleton an intersection would drop every message just
    // loaded; keep the merged insertion order instead of filtering to empty.
    final order = _messageOrderIds[conversationId];
    _messagesCache[conversationId] = order == null
        ? byId.values.toList(growable: true)
        : [
            for (final id in order)
              if (byId[id] != null) byId[id]!,
          ];
    final cached = _messagesCache[conversationId]!;
    if (order == null && cached.every((m) => m.storageOrder != null)) {
      cached.sort((a, b) => a.storageOrder!.compareTo(b.storageOrder!));
    }
    _touchMessageCache(conversationId);
    return true;
  }

  void _touchMessageCache(String conversationId) {
    final messages = _messagesCache.remove(conversationId);
    if (messages != null) _messagesCache[conversationId] = messages;
  }

  /// Drop reloadable history when the app goes into the background. Current,
  /// temporary and still-generating conversations keep their in-memory state.
  void releaseInactiveMessageCaches(Set<String> keepConversationIds) {
    _messagesCache.removeWhere((id, messages) {
      if (id == _currentConversationId ||
          keepConversationIds.contains(id) ||
          _temporaryConversationIds.contains(id) ||
          messages.any((message) => message.isStreaming)) {
        return false;
      }
      for (final message in messages) {
        _evictMessageCaches(message.id);
      }
      return true;
    });
  }

  int _estimateCachedMessageBytes(ChatMessage message) {
    // Charge raw parts and decoded tool structures without re-encoding their
    // JSON on every insertion. This intentionally overestimates shared strings.
    var bytes =
        256 +
        (message.reasoningText?.length ?? 0) * 2 +
        (message.translation?.length ?? 0) * 2 +
        (message.reasoningSegmentsJson?.length ?? 0) * 2;
    for (final part in message.parts) {
      bytes += part.encodePayload().length * (part is ToolCallPart ? 4 : 2);
    }
    final artifacts =
        _providerArtifactsCache[message.id] ?? message.providerArtifactSnapshot;
    for (final payload in artifacts.values) {
      bytes += payload.length * 2;
    }
    return bytes;
  }

  @visibleForTesting
  int get debugCachedMessageBytes => _messagesCache.entries
      .where((entry) => !_temporaryConversationIds.contains(entry.key))
      .expand((entry) => entry.value)
      .fold(0, (sum, message) => sum + _estimateCachedMessageBytes(message));

  void _trimMessageCacheToBudget() {
    var entries = 0;
    var bytes = 0;
    final sizes = <String, int>{};
    for (final entry in _messagesCache.entries) {
      if (_temporaryConversationIds.contains(entry.key)) continue;
      for (final message in entry.value) {
        if (message.isStreaming) continue;
        final size = _estimateCachedMessageBytes(message);
        sizes[message.id] = size;
        entries++;
        bytes += size;
      }
    }
    for (final conversation in _messagesCache.entries.toList()) {
      if (_temporaryConversationIds.contains(conversation.key)) continue;
      if (entries <= _messageCacheMaxEntries &&
          bytes <= _messageCacheMaxBytes) {
        break;
      }
      final retained = <ChatMessage>[];
      for (final message in conversation.value) {
        if (!message.isStreaming &&
            (entries > _messageCacheMaxEntries ||
                bytes > _messageCacheMaxBytes)) {
          entries--;
          bytes -= sizes[message.id] ?? 0;
          _evictMessageCaches(message.id);
        } else {
          retained.add(message);
        }
      }
      _messagesCache[conversation.key] = retained;
    }
  }

  void _enforceMessageCacheLimits() {
    _trimMessageCacheToBudget();
    final retainedIds = {
      for (final messages in _messagesCache.values)
        for (final message in messages) message.id,
    };
    _toolEventsCache.removeWhere((id, _) => !retainedIds.contains(id));
    _providerArtifactsCache.removeWhere((id, _) => !retainedIds.contains(id));
  }

  Future<void> Function(String? id, {Set<String>? messages, String? group})?
  beforeRemovingSubtask;
  Map<String, List<String>>? _subagentsByParent;
  int _subtaskRevision = 0;
  int get subtaskRevision => _subtaskRevision;

  void _invalidateSubtaskIndex() {
    _subagentsByParent = null;
    _subtaskRevision++;
  }

  List<Conversation> subtasksFor(
    String parentId, {
    String? messageId,
    String? callId,
  }) {
    final index = _subagentsByParent ??= _indexSubagents();
    return [
      for (final id in index[parentId] ?? const <String>[])
        if (getConversation(id)?.forSubagentCall(messageId, callId)
            case final child?)
          child,
    ];
  }

  Map<String, List<String>> _indexSubagents() {
    final index = <String, List<String>>{};
    for (final child in _conversationsCache.values.followedBy(
      _draftConversations.values,
    )) {
      if (child.subagent?['parent'] case final String parent) {
        (index[parent] ??= []).add(child.id);
      }
    }
    return index;
  }

  Future<void> createSubtasks(
    String parent,
    String message,
    List<Conversation> children,
  ) async {
    if (isArchived(parent)) throw StateError('conversation_missing');
    if (isTemporaryConversation(parent)) {
      if (!getMessages(parent).any((m) => m.id == message)) {
        throw StateError('parent_message_removed');
      }
      for (final child in children) {
        _temporaryConversationIds.add(child.id);
        _draftConversations[child.id] = child;
      }
    } else {
      await _repo.putSubagentConversations(parent, message, children);
      for (final child in children) {
        _conversationsCache[child.id] = child;
      }
    }
    _invalidateSubtaskIndex();
    notifyListeners();
  }

  bool _isListed(Conversation conversation) =>
      !_unpublishedForks.contains(conversation.id) &&
      conversation.archivedAtMillis == null &&
      conversation.subagent == null;

  /// Same scope as [getAllConversations], without copying or sorting the list.
  Conversation? getListedConversation(String id) {
    final conversation = _conversationsCache[id];
    return _initialized && conversation != null && _isListed(conversation)
        ? conversation
        : null;
  }

  List<Conversation> getAllConversations() {
    if (!_initialized) return [];
    final cached = _sortedConversationsCache;
    if (cached != null &&
        _sortedConversationsCacheRevision == _conversationListRevision) {
      return List<Conversation>.of(cached);
    }
    final conversations = _conversationsCache.values.where(_isListed).toList();
    conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    _sortedConversationsCache = conversations;
    _sortedConversationsCacheRevision = _conversationListRevision;
    return List<Conversation>.of(conversations);
  }

  List<Conversation> getAllCompleteConversations() {
    return _conversationsCache.values
        .where((c) => !_unpublishedForks.contains(c.id))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  List<Conversation> getPinnedConversations() {
    return getAllConversations().where((c) => c.isPinned).toList();
  }

  Conversation? getConversation(String id) {
    if (!_initialized) return null;
    return _conversationsCache[id] ?? _draftConversations[id];
  }

  Conversation? getCompleteConversation(String id) {
    if (_unpublishedForks.contains(id) || isArchived(id)) return null;
    return getConversation(id);
  }

  Conversation? _conversationForMessages(String conversationId) {
    if (!_initialized) return _draftConversations[conversationId];
    return _conversationsCache[conversationId] ??
        _draftConversations[conversationId];
  }

  int getMessageCount(String conversationId) {
    if (_temporaryConversationIds.contains(conversationId)) {
      return _messagesCache[conversationId]?.length ?? 0;
    }
    if (!_initialized) return 0;
    final count = _messageCounts[conversationId];
    if (count != null) return count;
    final orderLen = _messageOrderIds[conversationId]?.length;
    if (orderLen != null) return orderLen;
    return -1;
  }

  bool isMessageCountKnown(String conversationId) {
    return _messageCounts.containsKey(conversationId) ||
        _messageOrderIds.containsKey(conversationId);
  }

  /// Ids only, in message order; never hydrates messages into the LRU cache
  /// (import merge duplicate checks use this to avoid flushing the cache).
  Future<List<String>> getMessageIds(String conversationId) async {
    if (_temporaryConversationIds.contains(conversationId)) {
      return [
        for (final message
            in _messagesCache[conversationId] ?? const <ChatMessage>[])
          message.id,
      ];
    }
    if (!_initialized) return const <String>[];
    final cachedOrder = _messageOrderIds[conversationId];
    if (cachedOrder != null) return List<String>.of(cachedOrder);
    return _repo.getMessageIds(conversationId);
  }

  int getMessageIndex(String conversationId, String messageId) {
    if (_temporaryConversationIds.contains(conversationId)) {
      final messages = _messagesCache[conversationId];
      if (messages == null) return -1;
      return messages.indexWhere((message) => message.id == messageId);
    }
    return _messageOrderIds[conversationId]?.indexOf(messageId) ?? -1;
  }

  Map<String, int> getFirstMessageIndicesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) {
    if (!_initialized) return const <String, int>{};
    final ids = groupIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const <String, int>{};
    final cached = _firstGroupIndicesCache[conversationId] ?? const {};
    return {
      for (final id in ids)
        if (cached[id] != null) id: cached[id]!,
    };
  }

  Future<Map<String, int>> loadFirstMessageIndicesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async {
    final ids = groupIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const {};
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      final result = <String, int>{};
      final messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
      for (var i = 0; i < messages.length; i++) {
        final groupId = messages[i].groupId ?? messages[i].id;
        if (ids.contains(groupId)) result.putIfAbsent(groupId, () => i);
      }
      return result;
    }
    final loaded = await _repo.getFirstMessageIndicesForGroups(
      conversationId,
      ids,
    );
    _firstGroupIndicesCache
        .putIfAbsent(conversationId, () => {})
        .addAll(loaded);
    return loaded;
  }

  List<ChatMessage> getMessagesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) {
    if (!_initialized) return const <ChatMessage>[];
    final ids = groupIds.where((id) => id.isNotEmpty).toSet();
    if (ids.isEmpty) return const <ChatMessage>[];
    final messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
    return messages
        .where((message) => ids.contains(message.groupId ?? message.id))
        .toList(growable: false);
  }

  Future<List<ChatMessage>> loadVersionHeadersForRevisions(
    String conversationId,
    Set<String> revisionIds,
  ) {
    if (!_initialized ||
        _temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      final groups = {
        for (final message in getMessages(conversationId))
          if (revisionIds.contains(message.id)) ContextHistory.group(message),
      };
      return Future.value(getMessagesForGroups(conversationId, groups));
    }
    return _repo.getVersionHeadersForRevisions(conversationId, revisionIds);
  }

  /// Regeneration reads the selected revision at or after the fixed start.
  /// Compare group anchors, since an edit can be appended much later.
  Future<bool> isScheduledRerunTarget(String id, String messageId) async {
    final versions = await loadVersionHeadersForRevisions(id, {messageId});
    if (versions.isEmpty) return false;
    final group = ContextHistory.group(versions.first);
    final start = ContextHistory.fixedStart(
      (await loadContextMutationState(id)).operations,
    );
    if (start != null && start.anchorGroupId != group) {
      final anchor = await loadMessageVersionHeaders(id, [start.anchorGroupId]);
      final boundary = anchor.firstOrNull?.storageOrder;
      final order = versions.first.storageOrder;
      if (boundary == null || order == null || order < boundary) return false;
    }
    final selected = _selectTimelineRevision(
      versions,
      getConversation(id)?.versionSelections[group],
    );
    return selected.id == messageId && selected.role == 'user';
  }

  Future<List<ChatMessage>> loadMessageVersionHeaders(
    String conversationId,
    Iterable<String> groupIds,
  ) {
    if (!_initialized ||
        _temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return Future.value(getMessagesForGroups(conversationId, groupIds));
    }
    return _timelineRepository.getMessageVersionHeaders(
      conversationId,
      groupIds,
    );
  }

  Future<List<ChatMessage>> loadMessagesForGroups(
    String conversationId,
    Iterable<String> groupIds,
  ) async {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return getMessagesForGroups(conversationId, groupIds);
    }
    // Group-directed preload must not await / install the full order skeleton.
    // `_cacheLoadedMessages` merges bodies only when order is absent and never
    // creates a half `_messageOrderIds` or writes `_messageCounts` from a
    // partial group load (existence == complete).
    final messages = await _repo.getMessagesForGroups(conversationId, groupIds);
    _cacheLoadedMessages(conversationId, messages);
    await _cacheMessageArtifacts(messages);
    return messages;
  }

  /// Loads only the persisted revision ids of [conversationId]. Merge-dedup
  /// checks must not hydrate full messages into the cache, so this goes
  /// through the id-order skeleton instead of [loadMessages].
  Future<Set<String>> loadPersistedMessageIds(String conversationId) async {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return (_messagesCache[conversationId] ?? const <ChatMessage>[])
          .map((message) => message.id)
          .toSet();
    }
    if (!_initialized) return const <String>{};
    final order = await _loadMessageOrder(conversationId);
    return order.toSet();
  }

  Future<List<ConversationSearchMatch>> searchConversationMatches({
    required List<String> tokens,
    int limit = 200,
    bool includeAllRevisions = false,
    String? conversationId,
    String? excludeConversationId,
    String? assistantId,
  }) async {
    if (!_initialized ||
        (conversationId != null && isArchived(conversationId))) {
      return const <ConversationSearchMatch>[];
    }
    final matches = await _repo.searchConversationMatches(
      tokens: tokens,
      limit: limit,
      includeAllRevisions: includeAllRevisions,
      conversationId: conversationId,
      excludeConversationId: excludeConversationId,
      assistantId: assistantId,
      excludedConversationIds: Set<String>.of(_unpublishedForks),
    );
    return matches
        .where(
          (match) =>
              !_unpublishedForks.contains(match.conversationId) &&
              !isArchived(match.conversationId),
        )
        .toList();
  }

  /// Visible messages containing every one of [tokens], newest first.
  ///
  /// [assistantIds] keeps conversations owned by one of them or by nobody;
  /// null searches every conversation.
  Future<List<MessageSearchHit>> searchMessages({
    required List<String> tokens,
    Set<String>? assistantIds,
    int limit = 2000,
  }) async {
    if (!_initialized) return const <MessageSearchHit>[];
    return _repo.searchMessages(
      tokens: tokens,
      assistantIds: assistantIds,
      excludedConversationIds: {
        ..._unpublishedForks,
        ..._temporaryConversationIds,
        ..._discardedTemporaryConversationIds,
      },
      limit: limit,
    );
  }

  Future<Map<String, MessageSearchSnippet>> loadSearchSnippets(
    List<MessageSearchHit> hits,
    List<String> tokens,
  ) async {
    if (!_initialized || hits.isEmpty) return const {};
    return _repo.messageSearch.snippets(hits, tokens);
  }

  /// Text parts written since the search index last caught up.
  Future<int> pendingSearchIndexParts() async =>
      _initialized ? _repo.messageSearch.pendingCount() : 0;

  Future<void> catchUpSearchIndex({
    void Function(int remaining)? onProgress,
  }) async {
    if (_initialized) await _repo.messageSearch.catchUp(onProgress: onProgress);
  }

  /// The usage ledger behind the statistics page.
  Future<UsageLedgerRepository> usageLedger() async {
    if (!_initialized) await init();
    return _repo.usageLedger;
  }

  List<ChatMessage> getMessages(String conversationId) {
    if (!_initialized) return const [];
    return _messagesCache[conversationId] ?? const [];
  }

  // Same completeness judgment the loadMessages cache-hit branch uses.
  bool isConversationFullyCached(String conversationId) {
    if (!_initialized) return false;
    final cached = _messagesCache[conversationId];
    if (cached == null) return false;
    if (_temporaryConversationIds.contains(conversationId)) return true;
    // Complete pages are sorted using their stored row order. An unknown
    // order cannot become a full-history hit merely by collecting enough ids.
    if (!_messageOrderIds.containsKey(conversationId) &&
        cached.any((m) => m.storageOrder == null)) {
      return false;
    }
    final known =
        _messageCounts[conversationId] ??
        _messageOrderIds[conversationId]?.length;
    return known != null && cached.length == known;
  }

  static const int _titleSourceMaxChars = 3000;

  Future<String> generateSummarySource(
    String conversationId, {
    required int start,
    required int end,
  }) {
    if (!_initialized ||
        isTemporaryConversation(conversationId) ||
        end <= start) {
      return Future.value('');
    }
    return _repo.getConversationSummarySource(
      conversationId,
      start: start,
      end: end,
    );
  }

  /// Selected history in reverse chronological order for background readers.
  /// Read older pages only while the caller still needs more messages.
  Future<void> readSelectedMessageTextTail(
    String id, {
    required int start,
    required bool Function(Iterable<ChatMessageText>) visit,
  }) async {
    if (!_initialized) return;
    if (_temporaryConversationIds.contains(id) ||
        _draftConversations.containsKey(id)) {
      final selected = _collapseTitleVersions(
        _messagesCache[id] ?? [],
        getVersionSelections(id),
      );
      visit(
        selected.reversed
            .take(selected.length - start.clamp(0, selected.length))
            .map((m) => m.textProjection),
      );
      return;
    }
    await _repo.readSelectedMessageTextTail(
      id,
      start: start,
      pageSize: defaultHistoryPageSize,
      visit: visit,
    );
  }

  /// Builds the source text for LLM title generation.
  ///
  /// Uses only the supplied first message for early auto-titles. Otherwise
  /// collects the conversation tail (most recent ~3000 content characters,
  /// honoring the conversation's logical truncateIndex) identically on both
  /// paths: served from the cache when the conversation is fully cached,
  /// otherwise paged from the selected logical timeline.
  Future<String> generateTitleSource(
    String conversationId, {
    String? firstUserText,
  }) async {
    if (!_initialized) return '';
    if (_conversationForMessages(conversationId) == null) return '';
    if (firstUserText != null) {
      return truncateHeadUtf16Safe(
        'User: $firstUserText',
        _titleSourceMaxChars,
      );
    }
    final truncateIndex = getContextStartIndex(conversationId);

    final List<ChatMessage> source;
    final operations = await loadContextOperations(conversationId);
    if (operations.any((op) => !op.revoked)) {
      final effective = await loadSelectedContextMessages(
        conversationId,
        limit: 64,
      );
      source = _titleSourceTailWindow(effective, 0);
    } else if (isConversationFullyCached(conversationId)) {
      final selected = _collapseTitleVersions(
        _messagesCache[conversationId]!,
        getVersionSelections(conversationId),
      );
      final start = (truncateIndex >= 0 && truncateIndex <= selected.length)
          ? truncateIndex
          : 0;
      source = _titleSourceTailWindow(selected, start);
    } else {
      source = await _loadTitleSourceTail(
        conversationId,
        truncateIndex: truncateIndex,
      );
    }

    final joined = source
        .where((message) => message.content.isNotEmpty)
        .map(
          (message) =>
              '${message.role == 'assistant' ? 'Assistant' : 'User'}: '
              '${message.content}',
        )
        .join('\n\n');
    return truncateHeadUtf16Safe(joined, _titleSourceMaxChars);
  }

  Future<List<ChatMessage>> _loadTitleSourceTail(
    String conversationId, {
    required int truncateIndex,
  }) async {
    final selected = <ChatMessage>[];
    var chars = 0;
    String? beforeRevisionId;
    int? start;
    while (chars < _titleSourceMaxChars) {
      final page = await loadTimelinePage(
        conversationId,
        beforeRevisionId: beforeRevisionId,
        limit: defaultHistoryPageSize,
      );
      if (page == null || page.slots.isEmpty) break;
      start ??= (truncateIndex >= 0 && truncateIndex <= page.totalSlotCount)
          ? truncateIndex
          : 0;
      for (var i = page.slots.length - 1; i >= 0; i--) {
        final slot = page.slots[i];
        if (slot.identity.logicalIndex < start) break;
        selected.insert(0, slot.message);
        chars += slot.message.content.length;
        if (chars >= _titleSourceMaxChars) break;
      }
      if (chars >= _titleSourceMaxChars ||
          !page.hasMoreBefore ||
          page.slots.first.identity.logicalIndex <= start) {
        break;
      }
      beforeRevisionId = page.beforeRevisionId;
      if (beforeRevisionId == null) break;
    }
    return selected;
  }

  /// In-memory equivalent of [_loadTitleSourceTail]: walks the fully cached
  /// message list from the tail and keeps the most recent messages whose
  /// content totals at least [_titleSourceMaxChars] characters, so both
  /// `generateTitleSource` paths feed the model the same window.
  List<ChatMessage> _titleSourceTailWindow(
    List<ChatMessage> messages,
    int start,
  ) {
    final selected = <ChatMessage>[];
    var chars = 0;
    for (var i = messages.length - 1; i >= start; i--) {
      final message = messages[i];
      selected.insert(0, message);
      chars += message.content.length;
      if (chars >= _titleSourceMaxChars) break;
    }
    return selected;
  }

  List<ChatMessage> _collapseTitleVersions(
    List<ChatMessage> messages,
    Map<String, int> selections,
  ) {
    final byGroup = <String, List<ChatMessage>>{};
    final order = <String>[];
    for (final message in messages) {
      final groupId = message.groupId ?? message.id;
      byGroup
          .putIfAbsent(groupId, () {
            order.add(groupId);
            return <ChatMessage>[];
          })
          .add(message);
    }
    return [
      for (final groupId in order)
        _selectedTitleVersion(byGroup[groupId]!, selections[groupId]),
    ];
  }

  ChatMessage _selectedTitleVersion(
    List<ChatMessage> versions,
    int? selection,
  ) {
    versions.sort((a, b) => a.version.compareTo(b.version));
    if (selection != null) {
      for (final candidate in versions) {
        if (candidate.version == selection) return candidate;
      }
    }
    return versions.last;
  }

  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    if (!_initialized) return const [];
    // Require a known count: unknown (-1) must not short-circuit as a cache hit.
    if (isConversationFullyCached(conversationId)) {
      final messages = List<ChatMessage>.of(_messagesCache[conversationId]!);
      if (!_temporaryConversationIds.contains(conversationId)) {
        // This explicit full read already owns every body, so its identity
        // list needs no additional database query.
        _messageOrderIds.putIfAbsent(
          conversationId,
          () => messages.map((m) => m.id).toList(growable: true),
        );
        await _cacheMessageArtifacts(messages);
      }
      return messages;
    }
    final conversation =
        _conversationsCache[conversationId] ??
        _draftConversations[conversationId];
    if (conversation == null) return [];

    final revision = _contextRevisions[conversationId] ?? 0;
    final List<ChatMessage> messages;
    if (_temporaryConversationIds.contains(conversationId)) {
      messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
    } else {
      final total = await _resolveMessageCount(conversationId);
      messages = await _repo.getMessagesRange(
        conversationId,
        start: 0,
        limit: total,
      );
    }

    if (!_temporaryConversationIds.contains(conversationId)) {
      await _cacheMessageArtifacts(messages);
      if ((_contextRevisions[conversationId] ?? 0) != revision) {
        return loadMessages(conversationId);
      }
      // A full read sorted by message_order is the authoritative order; backfill
      // the skeleton so later windowed loads don't intersect against stale data.
      // Merge instead of replacing outright: a concurrent addMessage may have
      // appended ids while the reads above were in flight, and dropping them
      // here would lose them for good (_loadMessageOrder short-circuits on the
      // cached skeleton and never rebuilds it).
      final orderedIds = messages
          .map((message) => message.id)
          .toList(growable: true);
      final existingOrder = _messageOrderIds[conversationId];
      if (existingOrder != null && existingOrder.isNotEmpty) {
        final snapshotIds = orderedIds.toSet();
        for (final id in existingOrder) {
          if (!snapshotIds.contains(id)) orderedIds.add(id);
        }
      }
      _messageOrderIds[conversationId] = orderedIds;
      _messageCounts[conversationId] = orderedIds.length;
    }

    // Merge into the cache instead of replacing it: a concurrent addMessage
    // may have appended a message while the reads above were in flight, and
    // it must survive alongside the snapshot (mirrors the order skeleton
    // merge above).
    _cacheLoadedMessages(conversationId, messages);
    return messages;
  }

  Future<List<ChatMessage>> loadSelectedContextMessages(
    String conversationId, {
    required int limit,
    String? throughRevisionId,
    bool includeFollowingAssistant = false,
  }) => loadEffectiveContextMessages(
    conversationId,
    limit: limit,
    throughRevisionId: throughRevisionId,
    includeFollowingAssistant: includeFollowingAssistant,
  );

  /// Selected original messages for history-based bookkeeping such as world-book
  /// timers. Model requests must use loadSelectedContextMessages instead.
  Future<List<ChatMessage>> loadRawSelectedContextMessages(
    String conversationId, {
    required int limit,
    String? throughRevisionId,
    bool includeFollowingAssistant = false,
  }) async {
    if (!_initialized || limit <= 0) return const <ChatMessage>[];
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      final messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
      final groups = <String, List<ChatMessage>>{};
      final order = <String>[];
      for (final message in messages) {
        final groupId = message.groupId ?? message.id;
        if (!groups.containsKey(groupId)) order.add(groupId);
        groups.putIfAbsent(groupId, () => <ChatMessage>[]).add(message);
      }
      final selections = getVersionSelections(conversationId);
      final selected = <ChatMessage>[];
      for (final groupId in order) {
        final versions = groups[groupId]!
          ..sort((a, b) => a.version.compareTo(b.version));
        final version = selections[groupId];
        selected.add(
          versions.cast<ChatMessage?>().firstWhere(
                (message) => message!.version == version,
                orElse: () => null,
              ) ??
              versions.last,
        );
      }
      var end = selected.length;
      if (throughRevisionId != null) {
        final target = selected.indexWhere(
          (message) => message.id == throughRevisionId,
        );
        if (target < 0) return const <ChatMessage>[];
        end = target + 1;
        if (includeFollowingAssistant && selected[target].role == 'user') {
          final assistant = selected.indexWhere(
            (message) => message.role == 'assistant',
            target + 1,
          );
          if (assistant >= 0) end = assistant + 1;
        }
      }
      final boundedStart = (end - limit).clamp(0, end);
      return selected.sublist(boundedStart, end);
    }
    final messages = await _repo.getSelectedContextMessages(
      conversationId,
      limit: limit,
      throughRevisionId: throughRevisionId,
      includeFollowingAssistant: includeFollowingAssistant,
    );
    await _cacheMessageArtifacts(messages);
    return messages;
  }

  Future<int> getMaxMessageVersionForGroup(
    String conversationId,
    String groupId,
  ) {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      final versions = (_messagesCache[conversationId] ?? const <ChatMessage>[])
          .where((message) => (message.groupId ?? message.id) == groupId)
          .map((message) => message.version);
      return Future<int>.value(
        versions.isEmpty ? -1 : versions.reduce((a, b) => a > b ? a : b),
      );
    }
    return _repo.getMaxMessageVersionForGroup(conversationId, groupId);
  }

  Future<ContextMutationState> loadContextMutationState(String id) async {
    if (_initialized &&
        !_temporaryConversationIds.contains(id) &&
        !_draftConversations.containsKey(id)) {
      return _repo.readContextMutationState(id);
    }
    final operations = await loadContextOperations(id);
    return (
      revision: ContextHistory.operationsFingerprint(operations),
      operations: operations,
    );
  }

  Future<({List<ChatMessage> messages, List<ContextOperation> operations})>
  loadContextMutationPreview(String id, {required String expectedState}) async {
    if (_initialized &&
        !_temporaryConversationIds.contains(id) &&
        !_draftConversations.containsKey(id)) {
      final snapshot = await _repo.readContextMutationPreview(
        id,
        expectedState: expectedState,
      );
      await _cacheMessageArtifacts(snapshot.messages);
      return snapshot;
    }
    final operations = await loadContextOperations(id);
    if (ContextHistory.operationsFingerprint(operations) != expectedState) {
      throw StateError('context_changed');
    }
    return (
      messages: await loadRawSelectedContextMessages(id, limit: 0x7fffffff),
      operations: operations,
    );
  }

  Future<List<ChatMessage>> loadSelectedMessageProjections(
    String conversationId,
  ) async {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return loadRawSelectedContextMessages(
        conversationId,
        limit: _messagesCache[conversationId]?.length ?? 0,
      );
    }
    return _repo.getSelectedMessageProjections(conversationId);
  }

  Future<({String? targetGroupId, Set<String> removedGroups})>
  loadRegenerationSourceGroups(
    String conversationId,
    String revisionId, {
    required bool assistantAsNewReply,
    required bool deleteTrailingMessages,
  }) async {
    if (!_temporaryConversationIds.contains(conversationId) &&
        !_draftConversations.containsKey(conversationId)) {
      return _repo.getRegenerationSourceGroups(
        conversationId,
        revisionId,
        assistantAsNewReply: assistantAsNewReply,
        deleteTrailingMessages: deleteTrailingMessages,
      );
    }
    final selected = _collapseTitleVersions(
      _messagesCache[conversationId] ?? [],
      getVersionSelections(conversationId),
    );
    var keep = selected.indexWhere((m) => m.id == revisionId);
    if (keep < 0) return (targetGroupId: null, removedGroups: <String>{});
    String? target;
    if (selected[keep].role == 'assistant') {
      if (!assistantAsNewReply) target = ContextHistory.group(selected[keep]);
    } else if (keep + 1 < selected.length &&
        selected[keep + 1].role == 'assistant') {
      target = ContextHistory.group(selected[++keep]);
    }
    return (
      targetGroupId: target,
      removedGroups: deleteTrailingMessages
          ? selected.skip(keep + 1).map(ContextHistory.group).toSet()
          : <String>{},
    );
  }

  Stream<List<ConversationFindCandidate>> conversationFindCandidates(
    String conversationId, {
    bool Function()? isCurrent,
    ConversationFindPrefilter? prefilter,
    ConversationFindWorker? worker,
  }) async* {
    if (!_initialized || isCurrent?.call() == false) return;
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      final selected = _collapseTitleVersions(
        _messagesCache[conversationId] ?? [],
        getVersionSelections(conversationId),
      );
      var batch = <ConversationFindCandidate>[];
      for (final message in selected) {
        if (message.role != 'assistant' && message.role != 'user') continue;
        batch.add(ConversationFindCandidate(message));
        if (batch.length == ConversationFindCandidate.batchSize) {
          yield batch;
          if (isCurrent?.call() == false) return;
          batch = [];
        }
      }
      if (batch.isNotEmpty) yield batch;
    } else {
      yield* _repo.conversationFindCandidates(
        conversationId,
        isCurrent: isCurrent,
        prefilter: prefilter,
        worker: worker,
      );
    }
  }

  Future<bool> messageExists(String id) async {
    if (_cachedTemporaryMessage(id) != null) return true;
    return _repo.messageExists(id);
  }

  Future<List<ChatMessage>> loadMessagesByIds(List<String> ids) async {
    if (ids.isEmpty) return const <ChatMessage>[];
    final temporaryById = <String, ChatMessage>{
      for (final conversationId in _temporaryConversationIds)
        for (final message
            in _messagesCache[conversationId] ?? const <ChatMessage>[])
          message.id: message,
    };
    if (ids.every(temporaryById.containsKey)) {
      return [for (final id in ids) temporaryById[id]!];
    }
    final messages = await _repo.getMessagesByIds(ids);
    await _cacheMessageArtifacts(messages);
    return messages;
  }

  Future<Set<String>> loadMessageIdsForGroups(
    String conversationId,
    Set<String> groupIds,
  ) {
    if (_temporaryConversationIds.contains(conversationId) ||
        _draftConversations.containsKey(conversationId)) {
      return Future<Set<String>>.value({
        for (final message
            in _messagesCache[conversationId] ?? const <ChatMessage>[])
          if (groupIds.contains(message.groupId ?? message.id)) message.id,
      });
    }
    return _repo.getMessageIdsForGroups(conversationId, groupIds);
  }

  List<ChatMessage> getMessagesRange(
    String conversationId, {
    required int start,
    required int limit,
  }) {
    if (!_initialized || limit <= 0) return const [];
    if (_temporaryConversationIds.contains(conversationId)) {
      final messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
      final safeStart = start.clamp(0, messages.length).toInt();
      final end = (safeStart + limit).clamp(safeStart, messages.length).toInt();
      return messages.sublist(safeStart, end);
    }
    if (_conversationForMessages(conversationId) == null) return const [];
    final ids = _messageOrderIds[conversationId] ?? const <String>[];
    final safeStart = start.clamp(0, ids.length).toInt();
    final end = (safeStart + limit).clamp(safeStart, ids.length).toInt();
    final byId = {
      for (final message in _messagesCache[conversationId] ?? const [])
        message.id: message,
    };
    return [
      for (final id in ids.sublist(safeStart, end))
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<List<ChatMessage>> loadMessagesRange(
    String conversationId, {
    required int start,
    required int limit,
    bool cacheInTimeline = true,
  }) async {
    if (!_initialized || limit <= 0) return const <ChatMessage>[];

    if (_temporaryConversationIds.contains(conversationId)) {
      final messages = _messagesCache[conversationId] ?? const <ChatMessage>[];
      final safeStart = start.clamp(0, messages.length).toInt();
      final end = (safeStart + limit).clamp(safeStart, messages.length).toInt();
      return safeStart >= end
          ? const <ChatMessage>[]
          : messages.sublist(safeStart, end);
    }

    final conversation = _conversationForMessages(conversationId);
    if (conversation == null) {
      return const <ChatMessage>[];
    }

    await _loadMessageOrder(conversationId);

    final messages = await _repo.getMessagesRange(
      conversationId,
      start: start,
      limit: limit,
    );
    if (cacheInTimeline) {
      _cacheLoadedMessages(conversationId, messages);
      await _cacheMessageArtifacts(messages);
    }
    return messages;
  }

  List<ChatMessage> getRecentMessages(
    String conversationId, {
    int minMessages = defaultInitialMessageMin,
    int textBudget = defaultInitialTextBudget,
    int maxMessages = defaultInitialMessageMax,
  }) {
    final cached = _messagesCache[conversationId] ?? const <ChatMessage>[];
    if (cached.length <= maxMessages) return List.of(cached);
    return cached.sublist(cached.length - maxMessages);
  }

  Future<List<ChatMessage>> loadRecentMessages(
    String conversationId, {
    int minMessages = defaultInitialMessageMin,
    int textBudget = defaultInitialTextBudget,
    int maxMessages = defaultInitialMessageMax,
  }) async {
    if (!_initialized) return const <ChatMessage>[];

    final conversation = _conversationForMessages(conversationId);
    if (conversation == null) {
      return const <ChatMessage>[];
    }

    // Resolve unknown (-1) before empty short-circuit / clamp; -1 must never
    // reuse the total == 0 branch or become a clamp upper bound.
    final total = await _resolveMessageCount(conversationId);
    if (total == 0) return const <ChatMessage>[];
    final minCount = minMessages.clamp(1, total).toInt();
    final maxCount = maxMessages < minCount ? minCount : maxMessages;
    final budget = textBudget <= 0 ? defaultInitialTextBudget : textBudget;

    var start = total;
    var loaded = 0;
    var weight = 0;
    final selected = <ChatMessage>[];
    while (start > 0 && loaded < maxCount) {
      final batchStart = (start - defaultHistoryPageSize)
          .clamp(0, start)
          .toInt();
      final batch = await loadMessagesRange(
        conversationId,
        start: batchStart,
        limit: start - batchStart,
      );
      for (var i = batch.length - 1; i >= 0 && loaded < maxCount; i--) {
        final message = batch[i];
        selected.insert(0, message);
        loaded++;
        weight += _estimateInitialLoadWeight(message);
        if (loaded >= minCount && weight >= budget) break;
      }
      start = batchStart;
      if (loaded >= minCount && weight >= budget) break;
    }

    if (selected.isNotEmpty && selected.length.isOdd && start > 0) {
      final previous = await loadMessagesRange(
        conversationId,
        start: start - 1,
        limit: 1,
      );
      if (previous.isNotEmpty) {
        selected.insert(0, previous.first);
        start--;
      }
    }

    return selected;
  }

  int _estimateInitialLoadWeight(ChatMessage message) {
    final len = message.content.length;
    if (message.role == 'user') return len < 200 ? 200 : len;
    if (message.role == 'assistant') return (len * 0.8).round();
    return len;
  }

  Future<Conversation> createConversation({
    String? title,
    String? assistantId,
    bool activate = true,
  }) async {
    if (!_initialized) await init();
    if (activate) _discardTemporaryConversation(_currentConversationId);

    final conversation = Conversation(
      title: title ?? _defaultConversationTitle,
      assistantId: assistantId,
      extras: _extrasForNewConversation(assistantId),
    );

    await _saveConversation(conversation);
    if (activate) _currentConversationId = conversation.id;
    _enforceMessageCacheLimits();
    _bumpConversationListRevision();
    notifyListeners();
    return conversation;
  }

  Future<void> _saveConversation(Conversation conversation) async {
    if (_temporaryConversationIds.contains(conversation.id)) {
      _draftConversations[conversation.id] = conversation;
      return;
    }
    await loadContextOperations(conversation.id);
    conversation.truncateIndex = -1;
    await _repo.putConversation(conversation);
    _conversationsCache[conversation.id] = conversation;
  }

  // Apply edits to the latest snapshot inside the publication queue. A pin or
  // a completed summary must not undo an archive, a permission edit or a send.
  Future<Conversation?> _editConversation(
    String id,
    void Function(Conversation) edit, {
    bool Function(Conversation)? skipIf,
  }) => _serializeConversationPublication(id, () async {
    final current = _conversationsCache[id];
    if (current == null || skipIf?.call(current) == true) return null;
    edit(current);
    await _saveConversation(current);
    return current;
  });

  Future<void> _refreshConversation(String conversationId) async {
    if (_temporaryConversationIds.contains(conversationId)) return;
    final conversation = await _repo.getConversation(conversationId);
    if (conversation == null) {
      _conversationsCache.remove(conversationId);
    } else {
      _conversationsCache[conversationId] = conversation;
    }
  }

  // Create a draft conversation that is not persisted until first message arrives.
  Future<Conversation> createDraftConversation({
    String? title,
    String? assistantId,
    bool temporary = false,
    bool reuseNewEntry = false,
  }) async {
    if (!_initialized) await init();
    _discardTemporaryConversation(_currentConversationId);
    final existing = temporary || !reuseNewEntry
        ? null
        : _repo.composerDrafts.newEntry(assistantId);
    // Preset messages can persist a new entry before its first user send.
    // Keep its draft with the archived chat, not with the next blank chat.
    if (existing != null && !isArchived(existing.id)) {
      final restored = _conversationsCache[existing.id] ?? existing;
      if (!_conversationsCache.containsKey(restored.id)) {
        _draftConversations[restored.id] = restored;
      }
      _currentConversationId = restored.id;
      notifyListeners();
      return restored;
    }
    final conversation = Conversation(
      title: title ?? _defaultConversationTitle,
      assistantId: assistantId,
      extras: _extrasForNewConversation(assistantId),
    );
    _draftConversations[conversation.id] = conversation;
    if (!temporary && reuseNewEntry) {
      _repo.composerDrafts.registerNewEntry(conversation);
    }
    if (temporary) {
      _temporaryConversationIds.add(conversation.id);
      _messagesCache[conversation.id] = <ChatMessage>[];
    }
    _currentConversationId = conversation.id;
    _enforceMessageCacheLimits();
    notifyListeners();
    return conversation;
  }

  void _rememberDiscardedTemporaryConversation(String id) {
    _discardedTemporaryConversationIds.add(id);
    final messages = _messagesCache[id] ?? const <ChatMessage>[];
    _discardedTemporaryMessageIds.addAll(messages.map((message) => message.id));
  }

  void _discardTemporaryConversation(
    String? id, {
    bool alreadyStopping = false,
  }) {
    if (id == null || !_temporaryConversationIds.remove(id)) return;
    if (!alreadyStopping) unawaited(beforeRemovingSubtask?.call(id));
    for (final child in subtasksFor(id)) {
      _discardTemporaryConversation(child.id);
    }
    _invalidateSubtaskIndex();
    _temporaryImageSettings.remove(id);
    _temporaryCompressionSettings.remove(id);
    _contextCompression?.forget(id);
    _forgetContextRevision(id);
    _rememberDiscardedTemporaryConversation(id);
    unawaited(
      _repo.composerDrafts.removePrivateDirectory(id).catchError((Object _) {}),
    );
    final messages = _messagesCache[id] ?? const <ChatMessage>[];
    for (final message in messages) {
      _temporaryToolEvents.remove(message.id);
      _temporaryProviderArtifacts.remove(message.id);
    }
    _draftConversations.remove(id);
    _messagesCache.remove(id);
    if (_currentConversationId == id) {
      _currentConversationId = null;
    }
    _scheduleDueAssetMaintenance();
  }

  // Await only storage initialization, even when restoring the home UI failed.
  Future<void> _settleRecoveryStorage() async {
    final opening = _initFuture;
    if (opening == null) return;
    try {
      await opening;
    } catch (_) {
      // Recovery can still use the admitted repository after chat initialization fails.
    }
  }

  Future<void> deleteConversationForRecovery(String id) async {
    await _settleRecoveryStorage();
    if (_initialized) {
      await deleteConversation(id);
    } else {
      await _existingRepository!.deleteConversation(id);
    }
  }

  Future<void> deleteConversation(String id) async {
    _temporaryImageSettings.remove(id);
    _temporaryCompressionSettings.remove(id);
    if (!_initialized) return;
    _contextCompression?.forget(id);

    final deleted =
        await _deleteDraftConversation(id) ||
        await _deletePersistedConversation(id);
    if (!deleted) return;

    _queueAssetMaintenance();
    notifyListeners();
  }

  Future<Conversation?> duplicateConversation(String id) async {
    if (!_initialized) await init();
    await loadContextOperations(id);
    final duplicate = await _repo.duplicateConversation(id);
    if (duplicate == null) return null;

    _conversationsCache[duplicate.id] = duplicate;
    _messageOrderIds[duplicate.id] = List<String>.of(duplicate.messageIds);
    _messageCounts[duplicate.id] = duplicate.messageIds.length;
    _bumpConversationListRevision();
    notifyListeners();
    return duplicate;
  }

  Future<bool> _deleteDraftConversation(String id) async {
    if (!_draftConversations.containsKey(id)) return false;
    if (isTemporaryConversation(id)) {
      final stopped = beforeRemovingSubtask?.call(id);
      _discardTemporaryConversation(id, alreadyStopping: true);
      await stopped;
      await _repo.composerDrafts.delete(id);
      return true;
    }

    await _repo.composerDrafts.delete(id);
    _draftConversations.remove(id);
    final messages = _messagesCache[id] ?? const <ChatMessage>[];
    for (final message in messages) {
      _temporaryToolEvents.remove(message.id);
      _temporaryProviderArtifacts.remove(message.id);
    }
    _messagesCache.remove(id);
    _forgetContextRevision(id);
    if (_currentConversationId == id) {
      _currentConversationId = null;
    }
    return true;
  }

  Future<bool> _deletePersistedConversation(
    String id, {
    bool bump = true,
    ArchiveDeletion? archive,
  }) async {
    final conversation = _conversationsCache[id];
    if (conversation == null) return false;

    await beforeRemovingSubtask?.call(id);
    final children =
        archive?.childIds ?? subtasksFor(id).map((child) => child.id);
    await _repo.deleteConversation(id, archive: archive);
    for (final child in children) {
      _forgetDeletedConversation(child);
    }
    _forgetDeletedConversation(id);
    if (bump) _bumpConversationListRevision();
    return true;
  }

  void _forgetDeletedConversation(String id) {
    _invalidateSubtaskIndex();
    _conversationsCache.remove(id);
    // Stop any deferred/in-flight order backfill before clearing caches so a
    // late getMessageIds cannot resurrect order/count for a deleted id.
    final removedMessages = _messagesCache.remove(id);
    final removedOrder = _messageOrderIds.remove(id);
    _messageCounts.remove(id);
    _firstGroupIndicesCache.remove(id);
    final artifactMessageIds = <String>{
      if (removedMessages != null)
        for (final message in removedMessages) message.id,
      ...?removedOrder,
    };
    for (final messageId in artifactMessageIds) {
      _evictMessageCaches(messageId);
    }

    if (_currentConversationId == id) {
      _currentConversationId = null;
    }
    _forgetContextRevision(id);
  }

  Future<void> deleteConversationsForAssistant(String assistantId) async {
    if (!_initialized) await init();

    final targetId = assistantId.trim();
    if (targetId.isEmpty) return;

    final persistedConversationIds = _conversationsCache.values
        .where((conversation) => conversation.assistantId == targetId)
        .map((conversation) => conversation.id)
        .toList(growable: false);
    final draftConversationIds = _draftConversations.values
        .where((conversation) => conversation.assistantId == targetId)
        .map((conversation) => conversation.id)
        .toList(growable: false);

    var deleted = false;
    for (final id in _repo.composerDrafts.newEntriesForAssistant(targetId)) {
      if (!draftConversationIds.contains(id) &&
          !persistedConversationIds.contains(id)) {
        await _repo.composerDrafts.delete(id);
        deleted = true;
      }
    }
    for (final conversationId in draftConversationIds) {
      deleted = await _deleteDraftConversation(conversationId) || deleted;
    }
    for (final conversationId in persistedConversationIds) {
      deleted =
          await _deletePersistedConversation(conversationId, bump: false) ||
          deleted;
    }

    if (!deleted) return;
    _queueAssetMaintenance();
    _bumpConversationListRevision();
    notifyListeners();
  }

  /// Deletes each id once. Returns the number of conversations actually
  /// removed. Notifies and bumps the list revision at most once.
  Future<int> deleteConversations(Iterable<String> ids) async {
    if (!_initialized) await init();

    var count = 0;
    final seen = <String>{};
    for (final id in ids) {
      if (id.isEmpty || !seen.add(id)) continue;
      if (await _deleteDraftConversation(id) ||
          await _deletePersistedConversation(id, bump: false)) {
        count++;
      }
    }
    if (count == 0) return 0;
    _queueAssetMaintenance();
    _bumpConversationListRevision();
    notifyListeners();
    return count;
  }

  Future<List<({String path, String kind})>> _extractLocalAttachments(
    List<MessagePart> parts,
  ) async {
    final fromParts = <String, ({String path, String kind})>{};
    final previews = <String>{};
    for (final part in parts) {
      if (part is ImagePart) {
        // Unavailable placeholders stay in history for UI but must not enter
        // asset sync — missing files would otherwise dirty/throw forever.
        if (part.unavailable) continue;
        final uri = part.uri.trim();
        if (uri.isEmpty || uri.startsWith('http') || uri.startsWith('data:')) {
          continue;
        }
        final fixed = SandboxPathResolver.resolveForIo(uri);
        if (fixed == null) continue;
        fromParts['image:$fixed'] = (path: fixed, kind: 'image');
      } else if (part is FilePart) {
        if (part.unavailable) continue;
        final uri = part.uri.trim();
        if (uri.isEmpty || uri.startsWith('http') || uri.startsWith('data:')) {
          continue;
        }
        final fixed = SandboxPathResolver.resolveForIo(uri);
        if (fixed == null) continue;
        fromParts['file:$fixed'] = (path: fixed, kind: 'file');
      } else if (part is ToolCallPart) {
        final uri = part.browserPreviewImage;
        if (uri != null && previews.add(uri)) {
          final file = await McpImageSnapshot.localFile(uri);
          if (file != null) {
            // Keep the sandbox spelling after validating its real destination;
            // macOS /var can resolve to /private/var outside the lexical root.
            final path = SandboxPathResolver.resolveForIo(uri)!;
            fromParts['image:$path'] = (path: path, kind: 'image');
          }
        }
        for (final asset in chatImageAssetsFromPart(part)) {
          if (!asset.directAsset &&
              await McpImageSnapshot.localFile(asset.uri) == null) {
            continue;
          }
          final path = SandboxPathResolver.resolveForIo(asset.uri);
          if (path != null) {
            fromParts['image:$path'] = (path: path, kind: 'image');
          }
        }
      }
    }
    return List.unmodifiable(fromParts.values);
  }

  /// Image sources eligible for OCR identity: local files and data URLs.
  ///
  /// Parts-only — content-marker fallback is intentionally unsupported.
  List<String> _extractOcrImageSourcesFromMessage(ChatMessage message) {
    final fromParts = <String>[];
    for (final part in message.parts) {
      if (part is! ImagePart) continue;
      final path = part.uri.trim();
      if (path.isEmpty || path.startsWith('http')) continue;
      if (path.startsWith('data:')) {
        fromParts.add(path);
      } else {
        final resolved = SandboxPathResolver.resolveForIo(path);
        if (resolved != null) fromParts.add(resolved);
      }
    }
    return fromParts;
  }

  bool _messageCanOwnAssets(ChatMessage message) => message.parts.any(
    (part) =>
        part is ImagePart ||
        part is FilePart ||
        (part is ToolCallPart &&
            (part.browserPreviewImage != null ||
                chatImageAssetsFromPart(part).isNotEmpty)) ||
        (part is MalformedPart && part.isAttachmentKind),
  );

  Future<void> _backfillAssetReferences(Directory appDataDir) async {
    try {
      await clearStaleImageStages(appDataDir);
    } on FileSystemException catch (error) {
      debugPrint('Could not clear abandoned image writes: $error');
    }
    final targetRoot = p.normalize(appDataDir.absolute.path);
    final maintenance = await _repo.readAssetMaintenanceState(
      version: _assetReferenceBackfillVersion,
      targetRoot: targetRoot,
    );
    final includeLegacyCandidates = maintenance.backfill;
    if (maintenance.pendingImageRemoval) {
      await recoverStoredChatAttachmentRemoval(targetRoot);
    }
    final copies = await AttachmentFileLock.synchronized(
      () => _repo.mediaRepository.adoptChatOriginals(
        prepare: (candidates) =>
            compute(_prepareCreationOriginals, (targetRoot, candidates)),
        identicalReferences: (candidates) =>
            compute(_identicalCreationCopies, (targetRoot, candidates)),
      ),
    );
    if (copies.isEmpty &&
        !includeLegacyCandidates &&
        !await _repo.hasPendingAssetReferenceSync()) {
      return;
    }
    var cursor = '';
    var loggedMalformedAttachment = false;
    while (true) {
      final messages = await _repo.getMessagesForAssetReferenceBackfill(
        afterMessageId: cursor,
        includeLegacyCandidates: includeLegacyCandidates,
      );
      if (messages.isEmpty) break;
      for (final message in messages) {
        cursor = message.id;
        try {
          final synchronized = await _synchronizeAssetParts(
            message.id,
            message.conversationId,
            message.parts,
          );
          if (!synchronized && !loggedMalformedAttachment) {
            debugPrint(
              'Asset reference backfill left malformed attachment revisions '
              'dirty; they will be retried on the next maintenance pass.',
            );
            loggedMalformedAttachment = true;
          }
        } catch (error) {
          debugPrint('Asset reference backfill skipped ${message.id}: $error');
        }
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (includeLegacyCandidates) {
      await _repo.markAssetReferenceBackfillComplete(
        version: _assetReferenceBackfillVersion,
        targetRoot: targetRoot,
      );
    }
    final database = _repo.databaseFile;
    if (copies.isNotEmpty && database != null) {
      await AttachmentFileLock.synchronized(() async {
        if (AttachmentFileLock.hasActiveTransientGeneration ||
            await _repo.hasActiveGenerations()) {
          return;
        }
        final check = await compute(_identicalCreationCopies, (
          targetRoot,
          copies,
        ));
        await StorageAttachmentUsage.deleteUnusedFiles(
          [
            for (final uri in check.identical)
              KelivoFileUri.resolveToAbsolute(uri, root: targetRoot)!,
          ],
          referenceDatabase: database,
          creationReferenceCopies: check.identical
              .where((uri) => KelivoFileUri.isGenerationReferenceSnapshot(uri))
              .toSet(),
        );
        if (!AttachmentFileLock.hasActiveTransientGeneration &&
            !await _repo.hasActiveGenerations()) {
          await _repo.mediaRepository.finishCopyCleanup({
            for (final entry in copies.entries)
              if (!check.retry.contains(entry.key)) entry.key: entry.value,
          });
        }
      });
    }
  }

  Future<void> runAssetReferenceMaintenance() async {
    if (!_initialized) await init();
    return _runAssetReferenceMaintenance(
      await AppDirectories.getContentDirectory(),
    );
  }

  Future<void> _runAssetReferenceMaintenance(Directory appDataDir) {
    final inFlight = _assetReferenceMaintenanceFuture;
    if (inFlight != null) return inFlight;
    late final Future<void> tracked;
    tracked = _backfillAssetReferences(appDataDir).whenComplete(() {
      if (identical(_assetReferenceMaintenanceFuture, tracked)) {
        _assetReferenceMaintenanceFuture = null;
      }
    });
    _assetReferenceMaintenanceFuture = tracked;
    return tracked;
  }

  Future<void> _backfillAssetReferencesForCurrentRoot() async {
    await runAssetReferenceMaintenance();
  }

  Future<bool> _synchronizeMessageAssets(ChatMessage message) =>
      _synchronizeAssetParts(message.id, message.conversationId, message.parts);

  Future<bool> _synchronizeAssetParts(
    String revisionId,
    String conversationId,
    List<MessagePart> parts,
  ) async {
    if (isTemporaryConversation(conversationId)) return true;
    if (parts.any((part) => part is MalformedPart && part.isAttachmentKind)) {
      // Parsing is insufficient to build an authoritative replacement set.
      // Preserve existing message_asset_rows and keep the revision retryable.
      await _repo.markMessageAssetReferencesDirty(revisionId);
      return false;
    }
    final appDataDir = await AppDirectories.getContentDirectory();
    final allowedRoots = [
      p.normalize(p.join(appDataDir.absolute.path, 'upload')),
      p.normalize(p.join(appDataDir.absolute.path, 'images')),
    ];
    final registrations = <MessageAssetRegistration>[];
    for (final attachment in await _extractLocalAttachments(parts)) {
      final normalizedPath = p.normalize(File(attachment.path).absolute.path);
      if (!allowedRoots.any((root) => p.isWithin(root, normalizedPath))) {
        continue;
      }
      final file = File(normalizedPath);
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        await _repo.markMessageAssetReferencesDirty(revisionId);
        throw StateError('asset_file_unavailable');
      }
      final contentHash = await _assetContentHash(file);
      registrations.add(
        MessageAssetRegistration(
          assetId: 'asset_$contentHash',
          contentHash: contentHash,
          path: SandboxPathResolver.canonicalize(normalizedPath),
          byteSize: await file.length(),
          kind: attachment.kind,
        ),
      );
    }
    await _repo.replaceMessageAssetReferences(
      conversationId: conversationId,
      revisionId: revisionId,
      assets: registrations,
    );
    return true;
  }

  static Future<String> _hashAssetFile(File file) {
    final path = file.path;
    return Isolate.run(
      () async => (await sha256.bind(File(path).openRead()).first).toString(),
    );
  }

  Future<void> _synchronizeMessageAssetsBestEffort(ChatMessage message) async {
    try {
      await _synchronizeMessageAssets(message);
    } catch (error) {
      // Message persistence is authoritative. The message transaction queues
      // relevant revisions first, so a failed asset-index update is retried by
      // the bounded startup backfill instead of failing the send.
      debugPrint('Message asset synchronization failed: $error');
    }
  }

  Future<void> _synchronizePersistedMessageAssetsBestEffort(String id) async {
    try {
      final message = await _repo.getMessage(id);
      if (message != null) await _synchronizeMessageAssets(message);
    } catch (error) {
      debugPrint('Message asset synchronization failed: $error');
    }
  }

  Future<void> _migrateSandboxPaths() async {
    if (SandboxPathResolver.docsDir == null) {
      await SandboxPathResolver.init();
    }
    final targetRoot = SandboxPathResolver.docsDir;
    if (targetRoot == null || targetRoot.isEmpty) {
      throw StateError('sandbox_path_resolver_not_ready');
    }
    final result = await _repo.migrateSandboxPaths(
      targetVersion: 1,
      targetRoot: targetRoot,
      rewriteUri: SandboxPathResolver.canonicalize,
    );
    if (result.skippedParts > 0) {
      debugPrint(
        'Sandbox path migration completed with '
        '${result.skippedParts} malformed attachment parts unchanged.',
      );
    }
  }

  /// Reset stale isStreaming flags left over from a previous app crash or
  /// force-quit.  After a fresh launch no message can be actively streaming,
  /// so any persisted `isStreaming: true` is stale and must be cleared to
  /// avoid stuck loading indicators.
  ///
  Future<void> _resetStaleStreamingFlags() async {
    await _repo.resetStaleStreamingState();
  }

  bool get hasTransientGeneration => _temporaryConversationIds.any(
    (id) => (_messagesCache[id] ?? const <ChatMessage>[]).any(
      (message) => message.isStreaming,
    ),
  );

  void _scheduleDueAssetMaintenance() {
    if (!_initialized || _closing || _dueAssetCheck != null) return;
    // Let the committed reply finish even when a backup holds the file lock.
    _dueAssetCheck = Future<void>(() async {
      try {
        if (!_closing && await _repo.hasDueAssetGc()) {
          _queueAssetMaintenance();
        }
      } catch (error) {
        debugPrint('Deferred asset cleanup failed: $error');
      } finally {
        _dueAssetCheck = null;
      }
    });
  }

  AttachmentReferenceReader? _captureTemporaryReferences() =>
      _captureAttachmentReferences([
        for (final id in _temporaryConversationIds) ...?_messagesCache[id],
      ], _temporaryToolEvents);

  AttachmentReferenceReader? _captureAttachmentReferences(
    Iterable<ChatMessage> messages,
    Map<String, List<Map<String, dynamic>>> toolEvents,
  ) {
    if (messages.isEmpty) return null;
    return _attachmentReader(
      SandboxPathResolver.docsDir ?? '',
      _sharedFileSessions(),
      [
        for (final message in messages)
          (
            conversationId: message.conversationId,
            title: getConversation(message.conversationId)?.title ?? '',
            parts: message.parts,
            events: toolEvents[message.id] ?? const <Map<String, dynamic>>[],
          ),
      ],
    );
  }

  Map<String, String> _sharedFileSessions() {
    final index = _subagentsByParent ??= _indexSubagents();
    return {
      for (final children in index.values)
        for (final id in children)
          if (getConversation(id)?.fileSessionId case final owner?
              when owner != id)
            id: owner,
    };
  }

  // Build this closure in a static method so it carries only the snapshot,
  // never ChatService, a database connection, or a live HiveObject.
  static AttachmentReferenceReader _attachmentReader(
    String root,
    Map<String, String> fileSessions,
    List<
      ({
        String conversationId,
        String title,
        List<MessagePart> parts,
        List<Map<String, dynamic>> events,
      })
    >
    messages,
  ) => () {
    final references = <String, Map<String, String>>{};
    for (final message in messages) {
      final id = message.conversationId;
      void add(String uri) {
        final source = resolveStorageSessionReference(
          uri,
          id,
          root,
          fileSessions: fileSessions,
        );
        references.putIfAbsent(source, () => {})[id] = message.title;
      }

      for (final part in message.parts) {
        final uris = switch (part) {
          ImagePart(:final uri) || FilePart(:final uri) => [uri],
          ToolCallPart() => storageToolAttachmentUris(
            jsonDecode(part.payloadJson),
            root,
            id,
          ),
          TextPart(:final text) => markdownImageSources(
            text,
            includeLinks: true,
          ),
          _ => const <String>[],
        };
        uris.forEach(add);
      }
      for (final event in message.events) {
        storageToolAttachmentUris(event, root, id).forEach(add);
      }
    }
    return references;
  };

  void _queueAssetMaintenance() {
    if (_closing || _queuedAssetMaintenance != null) {
      return;
    }

    // A pass sees all changes made before it acquires the lock. Changes
    // during the pass can schedule another one.
    final queued = Object();
    _queuedAssetMaintenance = queued;
    unawaited(
      AttachmentFileLock.synchronized(() async {
        if (!identical(_queuedAssetMaintenance, queued)) return;
        _queuedAssetMaintenance = null;
        final maintenance = _runAssetMaintenance(stopOnClose: true);
        _activeAssetMaintenance = maintenance;
        try {
          await maintenance;
        } finally {
          _activeAssetMaintenance = null;
        }
      }),
    );
  }

  Future<void> runAssetMaintenance({DateTime? now}) =>
      AttachmentFileLock.synchronized(() => _runAssetMaintenance(now: now));

  Future<void> _runAssetMaintenance({
    DateTime? now,
    bool stopOnClose = false,
  }) async {
    bool stopping() => stopOnClose && _closing;
    try {
      if (await _repo.hasTrackedAssets()) {
        await _collectUnreferencedAssets(
          (now ?? DateTime.now()).toUtc(),
          stopping,
        );
      }
      // Tool sessions can leave empty directories even in a text-only library.
      if (!stopping()) await StorageAttachmentUsage.cleanSessions();
    } catch (error) {
      debugPrint('Asset maintenance failed: $error');
    }
  }

  Future<void> _collectUnreferencedAssets(
    DateTime effectiveNow,
    bool Function() stopping,
  ) async {
    final retentionDays = await _repo.getAttachmentRetentionDays();
    await _repo.applyAttachmentRetention(retentionDays);
    await _repo.scheduleUnreferencedAssetGc(
      notBefore: effectiveNow.add(Duration(days: retentionDays)),
    );
    final deletedPaths = <String>{};
    while (!stopping()) {
      final candidates = await _repo.claimAssetGc(
        now: effectiveNow,
        generationActive: AttachmentFileLock.hasActiveTransientGeneration,
        protectedPaths: {
          for (final uri
              in (await AttachmentFileLock.readTransientReferences()).keys) ...[
            uri,
            SandboxPathResolver.canonicalize(uri),
            ?SandboxPathResolver.resolveForIo(uri),
          ],
        },
      );
      if (candidates.isEmpty || stopping()) break;
      final imageUsage = await StorageAttachmentUsage.load();
      final appDataDir = await AppDirectories.getContentDirectory();
      final allowedRoots = [
        p.normalize(p.join(appDataDir.absolute.path, 'upload')),
        p.normalize(p.join(appDataDir.absolute.path, 'images')),
      ];
      for (final candidate in candidates) {
        // Let an in-flight file operation finish, including its rollback.
        // Unprocessed claims stay due for the next pass.
        if (stopping()) break;
        final paths = [
          candidate.path,
          candidate.thumbnailPath,
          ...candidate.additionalPaths,
        ].whereType<String>().toSet();
        final regularFiles = <File>[];
        final physicalPaths = <String>{};
        final sourcePaths = <String>{};
        Future<bool> generationInFlight() async =>
            AttachmentFileLock.hasActiveTransientGeneration ||
            await _repo.hasActiveGenerations();
        var safe = true;
        for (final candidatePath in paths) {
          final resolved = SandboxPathResolver.resolveForIo(candidatePath);
          if (resolved == null) {
            safe = false;
            break;
          }
          final normalized = p.normalize(File(resolved).absolute.path);
          if (imageUsage.isInUse(normalized)) {
            safe = false;
            break;
          }
          if (!allowedRoots.any((root) => p.isWithin(root, normalized))) {
            safe = false;
            break;
          }
          sourcePaths.add(normalized);
          final type = await FileSystemEntity.type(
            normalized,
            followLinks: false,
          );
          if (type == FileSystemEntityType.file) {
            if (imageUsage.isInUse(
              await File(normalized).resolveSymbolicLinks(),
            )) {
              safe = false;
              break;
            }
            final real = await File(normalized).resolveSymbolicLinks();
            if (physicalPaths.add(real)) regularFiles.add(File(normalized));
          } else if (type != FileSystemEntityType.notFound) {
            safe = false;
            break;
          }
        }
        if (!safe && !await generationInFlight()) {
          await _repo.deferAssetGc(
            candidate,
            notBefore: effectiveNow.add(const Duration(hours: 6)),
          );
        }
        if (!safe) continue;
        if (!await _repo.isAssetGcClaimStillValid(candidate)) {
          if (!await generationInFlight()) {
            await _repo.deferAssetGc(
              candidate,
              notBefore: effectiveNow.add(const Duration(hours: 6)),
            );
          }
          continue;
        }
        final quarantined = <({File original, File quarantine})>[];
        try {
          for (final file in regularFiles) {
            final quarantine = File(
              '${file.path}.kelivo-gc-${candidate.assetId}-'
              '${candidate.generation}',
            );
            if (await quarantine.exists()) {
              safe = false;
              break;
            }
            await file.rename(quarantine.path);
            quarantined.add((original: file, quarantine: quarantine));
          }
          if (!safe) continue;
          // A generation may have started after the initial snapshot.
          if (await generationInFlight()) {
            safe = false;
            continue;
          }
          final completed = await _repo.completeAssetGc(
            assetId: candidate.assetId,
            expectedGeneration: candidate.generation,
            path: candidate.path,
            additionalPaths: candidate.additionalPaths,
          );
          if (!completed) {
            if (!await generationInFlight()) {
              await _repo.deferAssetGc(
                candidate,
                notBefore: effectiveNow.add(const Duration(hours: 6)),
              );
            }
            continue;
          }
          for (final moved in quarantined) {
            await moved.quarantine.delete();
          }
          deletedPaths.addAll(sourcePaths);
          quarantined.clear();
        } finally {
          if (!safe && !await generationInFlight()) {
            await _repo.deferAssetGc(
              candidate,
              notBefore: effectiveNow.add(const Duration(hours: 6)),
            );
          }
          for (final moved in quarantined.reversed) {
            if (!await moved.original.exists() &&
                await moved.quarantine.exists()) {
              await moved.quarantine.rename(moved.original.path);
            }
          }
        }
      }
    }
    if (deletedPaths.isNotEmpty) {
      await deleteSessionAttachmentCopies(
        deletedPaths,
        sessionsDirectory: await AppDirectories.getSessionsDirectory(),
      );
    }
  }

  Future<Set<String>> existingBackupMessageIds(Iterable<String> ids) async {
    if (!_initialized) await init();
    return {
      ...await _repo.existingBackupMessageIds(ids),
      for (final id in _temporaryConversationIds)
        for (final m in _messagesCache[id] ?? const <ChatMessage>[]) m.id,
    };
  }

  Future<void> mergeBackupArtifacts(
    Map<String, List<Map<String, dynamic>>> toolEvents,
    Map<String, String> signatures,
  ) async {
    if (toolEvents.isEmpty && signatures.isEmpty) return;
    if (!_initialized) await init();
    final temporaryIds = {
      for (final id in _temporaryConversationIds)
        for (final message in _messagesCache[id] ?? const <ChatMessage>[])
          message.id,
    };
    await _repo.mergeBackupArtifacts(
      toolEvents: toolEvents,
      signatures: signatures,
      temporaryMessageIds: temporaryIds,
    );
    for (final id in temporaryIds) {
      if (toolEvents.containsKey(id) && getToolEvents(id).isEmpty) {
        await setToolEvents(id, toolEvents[id]!);
      }
      if (signatures.containsKey(id) &&
          (getGeminiThoughtSignature(id) ?? '').isEmpty) {
        await setGeminiThoughtSignature(id, signatures[id]!);
      }
    }
    // Refresh one retained revision at a time. Its persisted parts include
    // the new tool result, so normal cache eviction charges its full size.
    final cachedIds = [
      for (final entry in _messagesCache.entries)
        if (!_temporaryConversationIds.contains(entry.key))
          for (final message in entry.value)
            if (toolEvents.containsKey(message.id) ||
                signatures.containsKey(message.id))
              message.id,
    ];
    for (final id in cachedIds) {
      final previous = _cachedMessage(id);
      if (previous == null) continue;
      final message = previous.isStreaming
          ? previous
          : await _repo.getMessage(id);
      if (message == null) continue;
      await _cacheMessageArtifacts(
        [message],
        beforePublish: () =>
            identical(_cachedMessage(id), previous) &&
            _replaceCachedMessage(message),
      );
    }
    _enforceMessageCacheLimits();
    if (toolEvents.isNotEmpty) await _backfillAssetReferencesForCurrentRoot();
    notifyListeners();
  }

  Future<void> appendMessagesFromBackup(
    String conversationId,
    Iterable<ChatMessage> messages,
  ) async {
    if (!_initialized) await init();
    if (_temporaryConversationIds.contains(conversationId)) {
      for (final m in messages) {
        await addMessageDirectly(conversationId, m);
      }
      return;
    }
    final count = await _repo.appendBackupMessages(conversationId, messages);
    if (count == 0) return;
    _messagesCache.remove(conversationId);
    _messageOrderIds.remove(conversationId);
    _messageCounts.remove(conversationId);
    await _backfillAssetReferencesForCurrentRoot();
    await _refreshConversation(conversationId);
    _bumpContextRevision(conversationId);
    notifyListeners();
  }

  Future<void> restoreConversation(
    Conversation conversation,
    List<ChatMessage> messages,
  ) async {
    if (!_initialized) await init();
    await _repo.putMigrationBatch(
      conversations: [conversation],
      messages: messages.indexed.map(
        (entry) => (message: entry.$2, messageOrder: entry.$1),
      ),
      toolEventsByMessageId: const {},
      geminiSignaturesByMessageId: const {},
    );
    await _backfillAssetReferencesForCurrentRoot();
    await _refreshConversation(conversation.id);
    if (_temporaryConversationIds.contains(conversation.id)) {
      _messagesCache[conversation.id] = List.of(messages);
      _messageOrderIds[conversation.id] = messages.map((m) => m.id).toList();
    } else {
      _messagesCache.remove(conversation.id);
      _messageOrderIds.remove(conversation.id);
    }
    _messageCounts[conversation.id] = messages.length;
    if (conversation.archivedAtMillis != null) _scheduleArchiveCleanup();
    _bumpContextRevision(conversation.id);
    _bumpConversationListRevision();
    notifyListeners();
  }

  int _activeOverwrites = 0;
  bool get isReplacingData => _activeOverwrites > 0;

  /// Scheduled and interactive sends share this gate through the final
  /// cache reload. An old conversation must not be written back mid-restore.
  Future<void> _replaceData(Future<void> Function() replace) async {
    _activeOverwrites++;
    try {
      if (!_initialized) await init();
      await beforeRemovingSubtask?.call(null);
      await _contextCompression?.cancelAll();
      await replace();
    } finally {
      _activeOverwrites--;
    }
  }

  /// Publishes a fully parsed external import. Chat rows and the associated
  /// business patch commit in one transaction; caches and files change only
  /// after that transaction succeeds.
  Future<void> commitParsedImport({
    required BusinessRepository businessRepository,
    required bool overwrite,
    bool deleteUploads = true,
    required List<ParsedChatImportBatch> conversationBatches,
    required Map<String, List<ChatMessage>> messagesToAppend,
    required BusinessSnapshot Function(BusinessSnapshot current)
    transformBusiness,
  }) async {
    if (!_initialized) await init();
    Future<void> commit() => _repo.commitParsedImport(
      businessRepository: businessRepository,
      overwrite: overwrite,
      conversationBatches: conversationBatches,
      messagesToAppend: messagesToAppend,
      transformBusiness: transformBusiness,
    );

    if (overwrite) {
      return _replaceData(() async {
        await _repo.composerDrafts.overwrite(() async {
          await commit();
          await _resetAfterOverwriteRestore();
        });
        if (deleteUploads) await _deleteUploadDirectory();
      });
    }
    await commit();
    _clearPersistedMessageCache();
    await _backfillAssetReferencesForCurrentRoot();
    await _loadConversationsCache();
    notifyListeners();
  }

  Future<void> replaceAllDataFromBackup({
    required List<Conversation> conversations,
    required List<ChatMessage> messages,
    required Map<String, List<Map<String, dynamic>>> toolEventsByMessageId,
    required Map<String, String> geminiSignaturesByMessageId,
  }) => _replaceData(
    () => _repo.composerDrafts.overwrite(() async {
      await _repo.replaceBackupData(
        conversations: conversations,
        messages: ChatDatabaseRepository.orderBackupMessages(messages),
        toolEventsByMessageId: toolEventsByMessageId,
        geminiSignaturesByMessageId: geminiSignaturesByMessageId,
      );

      await _resetAfterOverwriteRestore();
    }),
  );

  /// Snapshot scheduling can inspect change fingerprints before it builds an
  /// archive, so pending UI writes must be observable at both entry points.
  Future<void> flushAcceptedUiState() =>
      chatRepositoryOrNull?.genUiStates.flush() ?? Future<void>.value();

  Future<ChatDatabaseSnapshotInfo> createBackupDatabaseSnapshot(
    File destinationFile, {
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool recovery = false,
    Duration timeout = const Duration(minutes: 10),
  }) async {
    if (recovery) await _settleRecoveryStorage();
    final recoveryFile = recovery ? _existingRepository?.databaseFile : null;
    if (!_initialized && recoveryFile == null) await init();
    await flushAcceptedUiState();
    final sourcePath = (recoveryFile ?? _databaseFile).path;
    final destinationPath = destinationFile.path;
    try {
      return await runBackupIsolate<ChatDatabaseSnapshotInfo, List<String>>(
        body: _createBackupSnapshotIsolate,
        payload: [sourcePath, destinationPath],
        cancelToken: cancelToken,
        onProgress: onProgress,
        timeout: timeout,
      );
    } catch (error) {
      Future<void> deleteDestination() async {
        try {
          if (await destinationFile.exists()) {
            await destinationFile.delete();
          }
        } catch (_) {}
      }

      if (!backupIsolateStillAlive(error)) {
        await deleteDestination();
      } else {
        final isolateExit = backupIsolateExitFuture(error);
        if (isolateExit != null) {
          unawaited(isolateExit.then((_) => deleteDestination()));
        }
      }
      rethrow;
    }
  }

  Future<BackupMergeReport> mergeDatabaseSnapshot(File snapshotFile) async {
    if (!_initialized) await init();
    final report = await _repo.mergeBackupSnapshot(snapshotFile);
    _clearPersistedMessageCache();
    await _backfillAssetReferencesForCurrentRoot();
    await _loadConversationsCache();
    notifyListeners();
    return report;
  }

  /// Chats-only merge/restore follow-up for imported conversations.
  Future<int> recomputeImportedAttachmentAvailability({
    required Iterable<String> conversationIds,
    required bool filesRestored,
  }) async {
    if (!_initialized) await init();
    final updated = await _repo.recomputeAttachmentAvailabilityForConversations(
      conversationIds: conversationIds,
      filesRestored: filesRestored,
    );
    if (updated > 0) {
      _clearPersistedMessageCache();
      notifyListeners();
    }
    return updated;
  }

  Future<void> _resetAfterOverwriteRestore() async {
    for (final id in _temporaryConversationIds) {
      _rememberDiscardedTemporaryConversation(id);
    }
    _messagesCache.clear();
    _draftConversations.clear();
    _temporaryConversationIds.clear();
    _temporaryImageSettings.clear();
    _temporaryCompressionSettings.clear();
    _temporaryToolEvents.clear();
    _temporaryProviderArtifacts.clear();
    _toolEventsCache.clear();
    _providerArtifactsCache.clear();
    _messageCounts.clear();
    _messageOrderIds.clear();
    _currentConversationId = null;
    await _backfillAssetReferencesForCurrentRoot();
    await _loadConversationsCache();
    await _contextCompression?.restore();
    notifyListeners();
  }

  Future<void> publishScheduledMessages({
    required Conversation conversation,
    required ChatMessage instruction,
    required ChatMessage response,
    required bool createConversation,
    String? expectedContextRevision,
  }) => _serializeConversationPublication(conversation.id, () async {
    final persisted = await _repo.publishScheduledMessages(
      conversation: conversation,
      instruction: instruction,
      response: response,
      createConversation: createConversation,
      expectedContextRevision: expectedContextRevision,
    );
    _conversationsCache[persisted.id] = persisted;
    _messageOrderIds.remove(persisted.id);
    _messagesCache.remove(persisted.id);
    _messageCounts.remove(persisted.id);
    _firstGroupIndicesCache.remove(persisted.id);
    _bumpConversationListRevision();
    notifyListeners();
  });

  // Add a message directly to an existing conversation (for merge mode)
  Future<void> addMessageDirectly(
    String conversationId,
    ChatMessage message,
  ) async {
    if (!_initialized) await init();

    if (_temporaryConversationIds.contains(conversationId)) {
      final messages = _messagesCache.putIfAbsent(conversationId, () => []);
      if (messages.any((m) => m.id == message.id)) return;
      messages.add(message);
      _messageOrderIds[conversationId] = messages.map((m) => m.id).toList();
      _messageCounts[conversationId] = messages.length;
      _bumpContextRevision(conversationId);
      notifyListeners();
      return;
    }
    final conversation = _conversationsCache[conversationId];
    if (conversation == null) return;
    final order = await _loadMessageOrder(conversationId);
    if (order.contains(message.id)) return;
    final persisted = await _repo.appendLinearMessageToConversation(
      conversation: conversation,
      message: message,
      touchUpdatedAt: false,
    );
    if (_messageCanOwnAssets(message)) {
      await _synchronizeMessageAssetsBestEffort(message);
    }
    _conversationsCache[conversationId] = persisted.conversation;
    order.add(message.id);
    _messageCounts[conversationId] = order.length;

    // Update cache
    if (_messagesCache.containsKey(conversationId)) {
      if (!_messagesCache[conversationId]!.any((m) => m.id == message.id)) {
        _messagesCache[conversationId]!.add(message);
      }
    }

    _bumpContextRevision(conversationId);
    notifyListeners();
  }

  // Conversation-scoped MCP servers selection
  List<String> getConversationMcpServers(String conversationId) {
    if (!_initialized) return const <String>[];
    final c =
        _conversationsCache[conversationId] ??
        _draftConversations[conversationId];
    return c?.mcpServerIds ?? const <String>[];
  }

  /// Null restores inheritance; an empty list explicitly disables all MCP.
  Future<void> setConversationMcpServers(
    String conversationId,
    List<String>? serverIds,
  ) => _serializeConversationPublication(conversationId, () async {
    if (!_initialized) await init();
    final ids = serverIds?.toSet().toList();
    final draft = _draftConversations[conversationId];
    if (draft != null) {
      final updated = draft.copyWith(
        mcpServerIds: ids ?? const [],
        extras: ConversationMcpSettings.updateExtras(
          draft.extras,
          override: ids != null,
        ),
        updatedAt: DateTime.now(),
      );
      _draftConversations[conversationId] = updated;
      _repo.composerDrafts.updateSeed(updated);
      _bumpContextRevision(conversationId);
      notifyListeners();
      return;
    }
    await _repo.updateConversationMcpServers(conversationId, ids);
    await _refreshConversation(conversationId);
    _bumpConversationListRevision();
    _bumpContextRevision(conversationId);
    notifyListeners();
  });

  Future<void> toggleConversationMcpServer(
    String conversationId,
    String serverId,
    bool enabled,
  ) async {
    final current = getConversationMcpServers(conversationId);
    final set = current.toSet();
    if (enabled) {
      set.add(serverId);
    } else {
      set.remove(serverId);
    }
    await setConversationMcpServers(conversationId, set.toList());
  }

  Future<void> renameConversation(
    String id,
    String newTitle, {
    String? expectedTitle,
  }) => _serializeConversationPublication(id, () async {
    final conversation = getConversation(id);
    if (conversation == null ||
        (expectedTitle != null && conversation.title != expectedTitle)) {
      return;
    }
    final now = DateTime.now();
    if (!_draftConversations.containsKey(id)) {
      // A read-only timeline can still be showing an unsaved legacy clear.
      // Its timestamp comes from updatedAt, which the rename will replace.
      if (conversation.truncateIndex >= 0) {
        await _repo.readContextOperations(id);
        conversation.truncateIndex = -1;
      }
      final renamed = await _repo.updateConversationTitle(
        id,
        newTitle,
        now,
        expectedTitle: expectedTitle,
      );
      if (!renamed) return;
      _bumpConversationListRevision();
    }
    final current = getConversation(id);
    if (current == null) return;
    current.title = newTitle;
    current.updatedAt = now;
    notifyListeners();
  });

  /// Updates the conversation summary generated by LLM.
  Future<void> updateConversationSummary(
    String id,
    String summary,
    int messageCount,
  ) async {
    if (!_initialized) return;

    if (_draftConversations.containsKey(id)) {
      final draft = _draftConversations[id]!;
      draft.summary = summary;
      draft.lastSummarizedMessageCount = messageCount;
      _bumpContextRevision(id);
      notifyListeners();
      return;
    }

    final edited = await _editConversation(id, (conversation) {
      conversation.summary = summary;
      conversation.lastSummarizedMessageCount = messageCount;
    });
    if (edited == null) return;
    _bumpContextRevision(id);
    notifyListeners();
  }

  /// Gets all conversations with non-empty summaries for a specific assistant.
  List<Conversation> getConversationsWithSummaryForAssistant(
    String assistantId,
  ) {
    if (!_initialized) return [];
    return getAllConversations()
        .where(
          (c) =>
              c.assistantId == assistantId &&
              c.summary != null &&
              c.summary!.trim().isNotEmpty,
        )
        .toList();
  }

  /// Clears the summary of a specific conversation.
  Future<void> clearConversationSummary(String conversationId) async {
    if (!_initialized) return;

    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      draft.summary = null;
      draft.lastSummarizedMessageCount = 0;
      _bumpContextRevision(conversationId);
      notifyListeners();
      return;
    }

    final edited = await _editConversation(conversationId, (conversation) {
      conversation.summary = null;
      conversation.lastSummarizedMessageCount = 0;
    });
    if (edited == null) return;
    _bumpContextRevision(conversationId);
    notifyListeners();
  }

  /// Reads extras, applies [update], writes the result, and refreshes the cache.
  Future<void> updateConversationExtras(
    String conversationId,
    Map<String, dynamic> Function(Map<String, dynamic> current) update, {
    Conversation? expectedOwner,
  }) async {
    final draft = _draftConversations[conversationId];
    if (draft != null) {
      if (expectedOwner != null &&
          draft.assistantId != expectedOwner.assistantId) {
        throw StateError('context_changed');
      }
      final extras =
          _initialized &&
              !_temporaryConversationIds.contains(conversationId) &&
              _repo.composerDrafts.isNewEntry(conversationId)
          ? await _repo.composerDrafts.updateNewEntryExtras(
              conversationId,
              update,
              expectedOwner: expectedOwner,
            )
          : update(Map<String, dynamic>.from(draft.extras));
      final current = _draftConversations[conversationId];
      if (current == null) throw StateError('conversation_not_found');
      _draftConversations[conversationId] = current.copyWith(extras: extras);
      _bumpContextRevision(conversationId);
      notifyListeners();
      return;
    }
    if (!_initialized) return;
    // Publish the refreshed snapshot in order with sends and title changes.
    await _serializeConversationPublication(conversationId, () async {
      await _repo.updateConversationExtras(
        conversationId,
        update,
        expectedOwner: expectedOwner,
      );
      await _refreshConversation(conversationId);
      _bumpContextRevision(conversationId);
      notifyListeners();
    });
  }

  Future<void> updateConversationSuggestions(
    String conversationId,
    List<String> suggestions,
  ) async {
    if (!_initialized) return;

    final clean = suggestions
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(3)
        .toList();

    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      draft.chatSuggestions = clean;
      notifyListeners();
      return;
    }

    final edited = await _editConversation(conversationId, (conversation) {
      conversation.chatSuggestions = clean;
    });
    if (edited == null) return;
    notifyListeners();
  }

  Future<void> clearConversationSuggestions(String conversationId) async {
    if (!_initialized) return;

    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      if (draft.chatSuggestions.isEmpty) return;
      draft.chatSuggestions = <String>[];
      notifyListeners();
      return;
    }

    final edited = await _editConversation(
      conversationId,
      (c) => c.chatSuggestions = <String>[],
      skipIf: (c) => c.chatSuggestions.isEmpty,
    );
    if (edited != null) notifyListeners();
  }

  Future<void> togglePinConversation(String id) async {
    if (!_initialized) return;

    if (_draftConversations.containsKey(id)) {
      final draft = _draftConversations[id]!;
      draft.isPinned = !draft.isPinned;
      notifyListeners();
      return;
    }
    final edited = await _editConversation(id, (conversation) {
      conversation.isPinned = !conversation.isPinned;
    });
    if (edited == null) return;
    _bumpConversationListRevision();
    notifyListeners();
  }

  /// Sets pin state to [pinned] for each id. Unchanged items are skipped.
  /// Returns how many conversations changed. Notifies and bumps at most once.
  Future<int> setConversationsPinned(Iterable<String> ids, bool pinned) async {
    if (!_initialized) await init();

    var changed = 0;
    final seen = <String>{};
    for (final id in ids) {
      if (id.isEmpty || !seen.add(id)) continue;
      if (_draftConversations.containsKey(id)) {
        final draft = _draftConversations[id]!;
        if (draft.isPinned == pinned) continue;
        draft.isPinned = pinned;
        changed++;
        continue;
      }
      final edited = await _editConversation(
        id,
        (c) => c.isPinned = pinned,
        skipIf: (c) => c.isPinned == pinned,
      );
      if (edited != null) changed++;
    }
    if (changed == 0) return 0;
    _bumpConversationListRevision();
    notifyListeners();
    return changed;
  }

  Future<bool> isUiContextCurrent(UiContextSource source) async {
    if (!_initialized) await init();
    return isTemporaryConversation(source.conversationId)
        ? _temporaryUiContextCurrent(source)
        : _repo.isUiContextCurrent(source);
  }

  bool _temporaryUiContextCurrent(UiContextSource source) {
    final message = _cachedTemporaryMessage(source.revisionId);
    final conversation = _draftConversations[source.conversationId];
    if (message == null || conversation == null) return false;
    final group = message.groupId ?? message.id;
    final revisions = (_messagesCache[source.conversationId] ?? [])
        .where((m) => (m.groupId ?? m.id) == group)
        .toList();
    return uiContextSourceMatches(
      source,
      message,
      selectedRevisionId: revisions.isEmpty
          ? null
          : _selectTimelineRevision(
              revisions,
              conversation.versionSelections[group],
            ).id,
    );
  }

  ChatMessage _withTemporaryUiContext(
    ChatMessage message,
    UiContextSubmission? request,
  ) {
    if (request == null) return message;
    if (message.role != 'user') throw StateError('ui_context_requires_user');
    final source = request.attachment.source;
    return message.copyWith(
      parts: request.resolve(
        message.parts,
        sourceIsCurrent: source != null && _temporaryUiContextCurrent(source),
      ),
    );
  }

  Future<ChatMessage> addMessage({
    required String conversationId,
    required String role,
    String content = '',
    List<MessagePart>? parts,
    List<QuoteRef> quotes = const [],
    String? modelId,
    String? providerId,
    int? totalTokens,
    bool isStreaming = false,
    String? reasoningText,
    DateTime? reasoningStartAt,
    DateTime? reasoningFinishedAt,
    String? groupId,
    int? version,
    bool selectVersion = false,
    String? temporaryAfterGroupId,
    UiContextSubmission? uiContext,
  }) => _serializeConversationPublication(conversationId, () async {
    if (!_initialized) await init();

    var conversation = _conversationsCache[conversationId];
    final temporary = _temporaryConversationIds.contains(conversationId);
    if (conversation == null) {
      final draft = temporary
          ? _draftConversations[conversationId]
          : _draftConversations[conversationId];
      if (draft != null) {
        conversation = draft;
      } else {
        conversation = Conversation(
          id: conversationId,
          title: _defaultConversationTitle,
          extras: _extrasForNewConversation(null),
        );
        if (temporary) {
          _draftConversations[conversationId] = conversation;
        }
      }
    }

    var message = ChatMessage(
      role: role,
      content: parts == null ? content : null,
      parts: parts,
      quotes: quotes,
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerId,
      totalTokens: totalTokens,
      isStreaming: isStreaming,
      reasoningText: reasoningText,
      reasoningStartAt: reasoningStartAt,
      reasoningFinishedAt: reasoningFinishedAt,
      groupId: groupId,
      version: version,
    );

    if (_discardedTemporaryConversationIds.contains(conversationId)) {
      _discardedTemporaryMessageIds.add(message.id);
      return message;
    }

    int? temporaryInsertIndex;
    if (temporary) {
      message = _withTemporaryUiContext(message, uiContext);
      if (temporaryAfterGroupId != null) {
        final messages = _messagesCache[conversationId]!;
        final anchorIndex = messages.indexWhere(
          (candidate) =>
              (candidate.groupId ?? candidate.id) == temporaryAfterGroupId,
        );
        if (anchorIndex < 0) {
          throw StateError('linear_message_group_missing');
        }
        temporaryInsertIndex = anchorIndex + 1;
        conversation.messageIds.insert(temporaryInsertIndex, message.id);
      } else {
        conversation.messageIds.add(message.id);
      }
      conversation.updatedAt = DateTime.now();
      if (selectVersion) {
        _revokeTemporaryContext(conversationId, {
          message.groupId ?? message.id,
        });
        conversation.versionSelections[message.groupId ?? message.id] =
            message.version;
      }
      _messagesCache.putIfAbsent(conversationId, () => <ChatMessage>[]);
    } else {
      if (temporaryAfterGroupId != null) {
        throw StateError('anchored_message_requires_temporary_conversation');
      }
      final persisted = await _repo.appendLinearMessageToConversation(
        conversation: conversation,
        message: message,
        selectVersion: selectVersion,
        uiContext: uiContext,
      );
      message = persisted.message;
      if (_messageCanOwnAssets(message)) {
        await _synchronizeMessageAssetsBestEffort(message);
      }
      _draftConversations.remove(conversationId);
      _conversationsCache[conversationId] = persisted.conversation;
      conversation = persisted.conversation;
      _messageCounts[conversationId] = await _repo.getMessageCount(
        conversationId,
      );
      final order = _messageOrderIds[conversationId];
      if (order != null && !order.contains(message.id)) order.add(message.id);
      // Persisted append touches updatedAt (list order) and may promote a
      // draft into the persisted list.
      _bumpConversationListRevision();
    }

    // Update cache
    final messages = _messagesCache.putIfAbsent(conversationId, () => []);
    if (temporaryInsertIndex == null) {
      messages.add(message);
    } else {
      messages.insert(temporaryInsertIndex, message);
    }
    _touchMessageCache(conversationId);
    _enforceMessageCacheLimits();
    _bumpContextRevision(conversationId);

    notifyListeners();
    return message;
  });

  Future<GenerationBeginResult> beginSendGeneration({
    required String conversationId,
    required List<MessagePart> userParts,
    List<QuoteRef> quotes = const [],
    required String modelId,
    required String providerId,
    DraftSubmission? draftSubmission,
    UiContextSubmission? uiContext,
  }) => _serializeConversationPublication(conversationId, () async {
    if (!_initialized) await init();
    if (isArchived(conversationId)) throw StateError('conversation_missing');
    if (isTemporaryConversation(conversationId)) {
      throw StateError('temporary_generation_is_not_persisted');
    }
    if (draftSubmission != null && getConversation(conversationId) == null) {
      throw StateError('conversation_missing');
    }
    final conversation =
        _conversationsCache[conversationId] ??
        _draftConversations[conversationId] ??
        Conversation(id: conversationId, title: _defaultConversationTitle);
    final userMessage = ChatMessage(
      id: draftSubmission?.id,
      role: 'user',
      parts: userParts,
      quotes: quotes,
      conversationId: conversationId,
    );
    final assistantMessage = ChatMessage(
      role: 'assistant',
      content: '',
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerId,
      isStreaming: true,
    );
    final result = await _repo.beginSendGeneration(
      conversation: conversation,
      userMessage: userMessage,
      assistantMessage: assistantMessage,
      runId: const Uuid().v4(),
      draftSubmission: draftSubmission,
      uiContext: uiContext,
    );
    await _publishGenerationBegin(result);
    return result;
  });

  Future<GenerationBeginResult> beginRegeneration({
    required String conversationId,
    required String modelId,
    required String providerId,
    required String groupId,
    required int version,
    required bool truncateFuture,
    String? expectedContextState,
  }) => _serializeConversationPublication(conversationId, () async {
    if (!_initialized) await init();
    if (isArchived(conversationId)) throw StateError('conversation_missing');
    if (isTemporaryConversation(conversationId)) {
      throw StateError('temporary_generation_is_not_persisted');
    }
    final conversation = _conversationsCache[conversationId];
    if (conversation == null) throw StateError('conversation_missing');
    final assistantMessage = ChatMessage(
      role: 'assistant',
      content: '',
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerId,
      isStreaming: true,
      groupId: groupId,
      version: version,
    );
    final children = subtasksFor(conversationId);
    await beforeRemovingSubtask?.call(conversationId, group: groupId);
    final result = await _repo.beginRegeneration(
      expectedContextState: expectedContextState,
      conversation: conversation,
      assistantMessage: assistantMessage,
      runId: const Uuid().v4(),
      truncateFuture: truncateFuture,
    );
    if (truncateFuture) {
      await _forgetRemovedSubtasks(children);
    } else {
      for (final child in children) {
        if (child.subagent!['group'] == groupId) {
          _forgetDeletedConversation(child.id);
        }
      }
    }
    if (truncateFuture) {
      _messagesCache.remove(conversationId);
      _messageOrderIds.remove(conversationId);
      _firstGroupIndicesCache.remove(conversationId);
    }
    await _publishGenerationBegin(result);
    return result;
  });

  Future<GenerationBeginResult> beginAssistantGeneration({
    required String conversationId,
    required String modelId,
    required String providerId,
    required String anchorGroupId,
    required bool truncateFuture,
    String? expectedContextState,
  }) => _serializeConversationPublication(conversationId, () async {
    if (!_initialized) await init();
    if (isArchived(conversationId)) throw StateError('conversation_missing');
    if (isTemporaryConversation(conversationId)) {
      throw StateError('temporary_generation_is_not_persisted');
    }
    final conversation = _conversationsCache[conversationId];
    if (conversation == null) throw StateError('conversation_missing');
    final assistantMessage = ChatMessage(
      role: 'assistant',
      content: '',
      conversationId: conversationId,
      modelId: modelId,
      providerId: providerId,
      isStreaming: true,
    );
    final children = truncateFuture
        ? subtasksFor(conversationId)
        : const <Conversation>[];
    final result = await _repo.beginAssistantGeneration(
      expectedContextState: expectedContextState,
      conversation: conversation,
      assistantMessage: assistantMessage,
      anchorGroupId: anchorGroupId,
      runId: const Uuid().v4(),
      truncateFuture: truncateFuture,
    );
    await _forgetRemovedSubtasks(children);
    _messagesCache.remove(conversationId);
    _messageOrderIds.remove(conversationId);
    _firstGroupIndicesCache.remove(conversationId);
    await _publishGenerationBegin(result);
    return result;
  });

  Future<void> _forgetRemovedSubtasks(List<Conversation> candidates) async {
    if (candidates.isEmpty) return;
    final existing = await _repo.existingConversationIds([
      for (final c in candidates) c.id,
    ]);
    final removed = candidates
        .where((child) => !existing.contains(child.id))
        .toList();
    if (removed.isEmpty) return;
    await beforeRemovingSubtask?.call(
      removed.first.subagent!['parent'] as String,
      messages: {
        for (final child in removed) child.subagent!['message'] as String,
      },
    );
    for (final child in removed) {
      _forgetDeletedConversation(child.id);
    }
  }

  Future<void> _publishGenerationBegin(GenerationBeginResult result) async {
    final conversationId = result.conversation.id;
    _draftConversations.remove(conversationId);
    _conversationsCache[conversationId] = result.conversation;
    final messages = [
      if (result.userMessage case final userMessage?) userMessage,
      result.assistantMessage,
    ];
    if (result.userMessage case final userMessage?
        when _messageCanOwnAssets(userMessage)) {
      await _synchronizeMessageAssetsBestEffort(userMessage);
    }
    _messageCounts[conversationId] = await _repo.getMessageCount(
      conversationId,
    );
    final order = _messageOrderIds[conversationId];
    for (final message in messages) {
      if (order != null && !order.contains(message.id)) order.add(message.id);
    }
    _messagesCache.putIfAbsent(conversationId, () => []).addAll(messages);
    _touchMessageCache(conversationId);
    _bumpConversationListRevision();
    _bumpContextRevision(conversationId);
    await loadContextOperations(conversationId, refresh: true);
    notifyListeners();
  }

  ChatMessage? _cachedTemporaryMessage(String messageId) {
    for (final entry in _messagesCache.entries) {
      if (!_temporaryConversationIds.contains(entry.key)) continue;
      for (final message in entry.value) {
        if (message.id == messageId) return message;
      }
    }
    return null;
  }

  bool _isTemporaryMessageId(String messageId) {
    return _cachedTemporaryMessage(messageId) != null;
  }

  bool _replaceCachedMessage(
    ChatMessage updatedMessage, {
    bool skipFinished = false,
  }) {
    final messages = _messagesCache[updatedMessage.conversationId];
    if (messages == null) return false;
    final index = messages.indexWhere((m) => m.id == updatedMessage.id);
    if (index >= 0) {
      if (skipFinished && !messages[index].isStreaming) return false;
      if (updatedMessage.storageOrder == null) {
        updatedMessage.hydrateStorageOrder(messages[index].storageOrder);
      }
      if (!updatedMessage.hasProviderArtifactSnapshot &&
          messages[index].hasProviderArtifactSnapshot) {
        updatedMessage.hydrateProviderArtifacts(
          messages[index].providerArtifactSnapshot,
        );
      }
      messages[index] = updatedMessage;
    }
    _touchMessageCache(updatedMessage.conversationId);
    return index >= 0;
  }

  Future<void> updateMessage(
    String messageId, {
    String? content,
    List<MessagePart>? parts,
    int? totalTokens,
    bool? isStreaming,
    String? reasoningText,
    DateTime? reasoningStartAt,
    DateTime? reasoningFinishedAt,
    String? translation,
    String? reasoningSegmentsJson,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? durationMs,
    int? reasoningTokens,
    int? cacheWriteTokens,
  }) {
    return _updateMessage(
      messageId,
      notify: true,
      content: content,
      parts: parts,
      totalTokens: totalTokens,
      isStreaming: isStreaming,
      reasoningText: reasoningText,
      reasoningStartAt: reasoningStartAt,
      reasoningFinishedAt: reasoningFinishedAt,
      translation: translation,
      reasoningSegmentsJson: reasoningSegmentsJson,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      cachedTokens: cachedTokens,
      durationMs: durationMs,
      reasoningTokens: reasoningTokens,
      cacheWriteTokens: cacheWriteTokens,
    );
  }

  Future<bool> updateFinishedMessageParts(
    String messageId,
    List<MessagePart> Function(List<MessagePart>) transform,
  ) async {
    if (!_initialized) return false;
    if (_isTemporaryMessageId(messageId)) {
      return _withTemporaryAttachmentLock(messageId, () async {
        final current = _cachedTemporaryMessage(messageId);
        if (current == null || current.isStreaming) return false;
        final updated = current.copyWith(parts: transform(current.parts));
        _replaceCachedMessage(updated);
        _temporaryToolEvents[messageId] = [
          for (final part in updated.parts.whereType<ToolCallPart>())
            ..._decodeMessageToolPart(part),
        ];
        _bumpContextRevision(updated.conversationId);
        notifyListeners();
        return true;
      });
    }
    final message = await _repo.updateFinishedMessageParts(
      messageId,
      transform,
    );
    if (message == null) return false;
    _cachePersistedCheckpoint(message, [
      for (final part in message.parts.whereType<ToolCallPart>())
        ..._decodeMessageToolPart(part),
    ]);
    await _synchronizeMessageAssetsBestEffort(message);
    if (_compressionHistoryCache?.id == message.conversationId) {
      _compressionHistoryCache = null;
    }
    _bumpContextRevision(message.conversationId);
    await loadContextOperations(message.conversationId, refresh: true);
    notifyListeners();
    return true;
  }

  /// Refresh only resident history after a storage worker changed attachment parts.
  /// Other revisions will be read from SQLite when their window is opened.
  Future<void> refreshRemovedChatAttachments(
    Iterable<String> owners,
    Set<String> revisions,
  ) async {
    if (!_initialized || revisions.isEmpty) return;
    final cached = <String, ChatMessage>{};
    for (final id in owners) {
      _bumpContextRevision(id);
      if (_compressionHistoryCache?.id == id) _compressionHistoryCache = null;
      for (final message in _messagesCache[id] ?? const <ChatMessage>[]) {
        if (revisions.contains(message.id)) cached[message.id] = message;
      }
    }
    for (final id in revisions) {
      _toolEventsCache.remove(id);
      _providerArtifactsCache[id]?.remove(responsesTurnArtifactKind);
    }
    if (cached.isNotEmpty) {
      final (messages, artifacts) = await (
        _repo.getMessagesByIds(cached.keys.toList()),
        _repo.getProviderArtifactsForMessages(
          cached.keys.toSet(),
          responsesTurnArtifactKind,
        ),
      ).wait;
      if (!_initialized) return;
      for (final message in messages) {
        final original = cached[message.id]!;
        if (!identical(_cachedMessage(message.id), original)) continue;
        final current = _providerArtifactsCache[message.id];
        final snapshot = {...original.providerArtifactSnapshot, ...?current}
          ..remove(responsesTurnArtifactKind);
        // A newer cache load or generation may have published since this read.
        final native =
            current?[responsesTurnArtifactKind] ?? artifacts[message.id];
        if (native != null) {
          snapshot[responsesTurnArtifactKind] = native;
          (_providerArtifactsCache[message.id] ??=
                  {})[responsesTurnArtifactKind] =
              native;
        }
        original.hydrateProviderArtifacts(snapshot);
        message.hydrateProviderArtifacts(snapshot);
        _replaceCachedMessage(message);
      }
    }
    if (!_initialized || _removedAttachmentRevisions.isClosed) return;
    _removedAttachmentRevisions.add(revisions);
    notifyListeners();
  }

  /// Update message content during streaming without triggering notifyListeners.
  /// This is used for streaming updates to avoid unnecessary rebuilds of
  /// widgets watching ChatService (e.g., side_drawer).
  Future<void> updateMessageSilent(
    String messageId, {
    String? content,
    int? totalTokens,
    bool? isStreaming,
    String? reasoningText,
    DateTime? reasoningStartAt,
    DateTime? reasoningFinishedAt,
    String? translation,
    String? reasoningSegmentsJson,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? durationMs,
    int? reasoningTokens,
    int? cacheWriteTokens,
  }) {
    return _updateMessage(
      messageId,
      notify: false,
      content: content,
      totalTokens: totalTokens,
      isStreaming: isStreaming,
      reasoningText: reasoningText,
      reasoningStartAt: reasoningStartAt,
      reasoningFinishedAt: reasoningFinishedAt,
      translation: translation,
      reasoningSegmentsJson: reasoningSegmentsJson,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      cachedTokens: cachedTokens,
      durationMs: durationMs,
      reasoningTokens: reasoningTokens,
      cacheWriteTokens: cacheWriteTokens,
      bumpContextRevision: false,
    );
  }

  // Partial-column writes only: concurrent writers updating disjoint fields
  // (e.g. translation vs. image sanitization) must not overwrite each other.
  Future<void> _updateMessage(
    String messageId, {
    required bool notify,
    String? content,
    List<MessagePart>? parts,
    int? totalTokens,
    bool? isStreaming,
    String? reasoningText,
    DateTime? reasoningStartAt,
    DateTime? reasoningFinishedAt,
    String? translation,
    String? reasoningSegmentsJson,
    int? promptTokens,
    int? completionTokens,
    int? cachedTokens,
    int? durationMs,
    int? reasoningTokens,
    int? cacheWriteTokens,
    bool bumpContextRevision = true,
  }) => _withTemporaryAttachmentLock(messageId, () async {
    if (!_initialized) return;

    final shouldBump =
        bumpContextRevision &&
        _shouldBumpContextRevision(
          content: content,
          parts: parts,
          reasoningText: reasoningText,
          reasoningSegmentsJson: reasoningSegmentsJson,
        );

    // Temporary conversations live only in memory.
    final temporaryMessage = _cachedTemporaryMessage(messageId);
    if (temporaryMessage != null) {
      if (!temporaryMessage.isStreaming &&
          ((content != null && content != temporaryMessage.content) ||
              parts != null)) {
        _revokeTemporaryContext(temporaryMessage.conversationId, {
          ContextHistory.group(temporaryMessage),
        });
      }
      _replaceCachedMessage(
        temporaryMessage.copyWith(
          content: content,
          parts: parts,
          totalTokens: totalTokens,
          isStreaming: isStreaming,
          reasoningText: reasoningText,
          reasoningStartAt: reasoningStartAt,
          reasoningFinishedAt: reasoningFinishedAt,
          translation: translation,
          reasoningSegmentsJson: reasoningSegmentsJson,
          promptTokens: promptTokens,
          completionTokens: completionTokens,
          cachedTokens: cachedTokens,
          durationMs: durationMs,
          reasoningTokens: reasoningTokens,
          cacheWriteTokens: cacheWriteTokens,
        ),
      );
      if (_compressionHistoryCache?.id == temporaryMessage.conversationId &&
          (content != null || parts != null)) {
        _compressionHistoryCache = null;
      }
      if (shouldBump) {
        _bumpContextRevision(temporaryMessage.conversationId);
      } else if (isStreaming != null) {
        _bumpCompressionHistoryRevision(temporaryMessage.conversationId);
      }
      if (notify) {
        notifyListeners();
      } else if (content != null || parts != null || isStreaming != null) {
        AttachmentFileLock.notifyTransientChanged();
      }
      return;
    }

    if (content != null || parts != null) {
      await _repo.markMessageAssetReferencesDirty(messageId);
    }

    final updatedMessage = await _repo.updateMessageFields(
      messageId,
      content: content,
      parts: parts,
      totalTokens: totalTokens,
      isStreaming: isStreaming,
      reasoningText: reasoningText,
      reasoningStartAt: reasoningStartAt,
      reasoningFinishedAt: reasoningFinishedAt,
      translation: translation,
      reasoningSegmentsJson: reasoningSegmentsJson,
      promptTokens: promptTokens,
      completionTokens: completionTokens,
      cachedTokens: cachedTokens,
      durationMs: durationMs,
      reasoningTokens: reasoningTokens,
      cacheWriteTokens: cacheWriteTokens,
    );
    if (updatedMessage == null) return;

    if (content != null || parts != null) {
      await _synchronizeMessageAssetsBestEffort(updatedMessage);
    }

    _replaceCachedMessage(updatedMessage);
    if (_compressionHistoryCache?.id == updatedMessage.conversationId &&
        (content != null || parts != null)) {
      _compressionHistoryCache = null;
    }
    if (shouldBump) {
      _bumpContextRevision(updatedMessage.conversationId);
      await loadContextOperations(updatedMessage.conversationId, refresh: true);
    } else if (isStreaming != null) {
      _bumpCompressionHistoryRevision(updatedMessage.conversationId);
    }
    if (notify) notifyListeners();
  });

  /// Persists one complete streaming snapshot without a read-before-write.
  Future<void> updateStreamingCheckpointSilent(
    ChatMessage message,
    List<Map<String, dynamic>> toolEvents, {
    String? generationRunId,
    int? checkpointSeq,
  }) => _withTemporaryAttachmentLock(message.conversationId, () async {
    if (!_initialized) return;

    if (_discardedTemporaryConversationIds.contains(message.conversationId)) {
      return;
    }
    if (isTemporaryConversation(message.conversationId)) {
      if (!_replaceCachedMessage(message, skipFinished: message.isStreaming)) {
        return;
      }
      if (_compressionHistoryCache?.id == message.conversationId) {
        _compressionHistoryCache = null;
      }
      _temporaryToolEvents[message.id] = List<Map<String, dynamic>>.of(
        toolEvents,
      );
      AttachmentFileLock.notifyTransientChanged();
      return;
    }

    final applied = await _repo.updateStreamingCheckpoint(
      message,
      toolEvents,
      generationRunId: generationRunId,
      checkpointSeq: checkpointSeq,
    );
    if (!applied) return;
    // Reopening during a stream should read its latest checkpoint. The open
    // dialog keeps a stable snapshot until finalization advances the revision.
    if (_compressionHistoryCache?.id == message.conversationId) {
      _compressionHistoryCache = null;
    }
    _cachePersistedCheckpoint(message, toolEvents);
  });

  void _cachePersistedCheckpoint(
    ChatMessage message,
    List<Map<String, dynamic>> toolEvents,
  ) {
    _toolEventsCache[message.id] = List<Map<String, dynamic>>.of(toolEvents);
    final artifacts = _providerArtifactsCache[message.id];
    if (artifacts != null &&
        artifacts.entries.any(
          (entry) => message.providerArtifactSnapshot[entry.key] != entry.value,
        )) {
      message.hydrateProviderArtifacts({
        ...message.providerArtifactSnapshot,
        ...artifacts,
      });
    }
    if (!_replaceCachedMessage(message)) {
      // A recovered tool turn may have been evicted before it resumed. Give
      // its native history and tool overlay a message owner before pruning.
      _mergeCachedMessages(message.conversationId, [message]);
    }
    if (!message.isStreaming) {
      // Other resumed runs can receive native replay artifacts before their
      // first checkpoint. Evict only the messages actually over budget here.
      _trimMessageCacheToBudget();
    }
  }

  Future<GenerationRun> transitionGenerationRun({
    required String id,
    required GenerationRunState expectedState,
    required int expectedStateRevision,
    required GenerationRunState nextState,
    String? errorCode,
  }) => _repo.transitionGenerationRun(
    id: id,
    expectedState: expectedState,
    expectedStateRevision: expectedStateRevision,
    nextState: nextState,
    updatedAt: DateTime.now().toUtc(),
    errorCode: errorCode,
  );

  Future<GenerationRun?> finalizeGenerationRunSilent({
    required ChatMessage message,
    required List<Map<String, dynamic>> toolEvents,
    required String? generationRunId,
    required GenerationRunState? expectedState,
    required int? expectedStateRevision,
    required GenerationRunState terminalState,
    int? checkpointSeq,
    String? errorCode,
  }) async {
    if (!_initialized) {
      message.hydrateGenerationState(terminalState);
      return null;
    }
    if (isTemporaryConversation(message.conversationId)) {
      await updateStreamingCheckpointSilent(message, toolEvents);
      message.hydrateGenerationState(terminalState);
      _bumpCompressionHistoryRevision(message.conversationId);
      notifyListeners();
      _scheduleDueAssetMaintenance();
      return null;
    }
    if (generationRunId == null) {
      await updateStreamingCheckpointSilent(message, toolEvents);
      message.hydrateGenerationState(terminalState);
      if (_messageCanOwnAssets(message) ||
          toolEvents.any(
            (event) =>
                browserPreviewImageFromToolEvent(event) != null ||
                chatImageAssetsFromToolEvent(event).isNotEmpty,
          )) {
        await _synchronizePersistedMessageAssetsBestEffort(message.id);
      }
      _bumpCompressionHistoryRevision(message.conversationId);
      notifyListeners();
      _scheduleDueAssetMaintenance();
      return null;
    }
    if (expectedState == null || expectedStateRevision == null) {
      throw StateError('generation_run_cursor_missing');
    }
    final run = await _repo.finalizeGenerationRun(
      message: message,
      toolEvents: toolEvents,
      generationRunId: generationRunId,
      expectedState: expectedState,
      expectedStateRevision: expectedStateRevision,
      terminalState: terminalState,
      checkpointSeq: checkpointSeq,
      errorCode: errorCode,
    );
    message.hydrateGenerationState(run.state);
    if (_messageCanOwnAssets(message) ||
        toolEvents.any(
          (event) =>
              browserPreviewImageFromToolEvent(event) != null ||
              chatImageAssetsFromToolEvent(event).isNotEmpty,
        )) {
      // Tool-event overlays may be ahead of the message's streaming parts.
      await _synchronizePersistedMessageAssetsBestEffort(message.id);
    }
    _cachePersistedCheckpoint(message, toolEvents);
    _bumpCompressionHistoryRevision(message.conversationId);
    notifyListeners();
    _scheduleDueAssetMaintenance();
    return run;
  }

  // Tool events persistence (per assistant message)
  List<Map<String, dynamic>> getToolEvents(String assistantMessageId) {
    if (!_initialized) return const <Map<String, dynamic>>[];
    final temporary = _temporaryToolEvents[assistantMessageId];
    if (temporary != null) return List<Map<String, dynamic>>.of(temporary);
    final events = _toolEventsCache[assistantMessageId];
    if (events != null) return List<Map<String, dynamic>>.of(events);
    final message = _cachedMessage(assistantMessageId);
    if (message == null) return const [];
    return List<Map<String, dynamic>>.of(
      _messageToolEvents[message] ??= [
        for (final part in message.parts.whereType<ToolCallPart>())
          ..._decodeMessageToolPart(part),
      ],
    );
  }

  ChatMessage? _cachedMessage(String id) {
    for (final messages in _messagesCache.values) {
      for (final message in messages) {
        if (message.id == id) return message;
      }
    }
    return null;
  }

  final _messageToolEvents = Expando<List<Map<String, dynamic>>>(
    'message tool events',
  );

  List<Map<String, dynamic>> getToolEventsForMessage(ChatMessage message) {
    final cached = getToolEvents(message.id);
    if (cached.isNotEmpty ||
        _temporaryToolEvents.containsKey(message.id) ||
        _toolEventsCache.containsKey(message.id)) {
      return cached;
    }
    return _messageToolEvents[message] ??= [
      for (final part in message.parts.whereType<ToolCallPart>())
        ..._decodeMessageToolPart(part),
    ];
  }

  static List<Map<String, dynamic>> _decodeMessageToolPart(ToolCallPart part) {
    try {
      final value = jsonDecode(part.payloadJson);
      return value is Map ? [Map<String, dynamic>.from(value)] : const [];
    } catch (_) {
      return const [];
    }
  }

  String? getProviderArtifactForMessage(ChatMessage message, String kind) =>
      message.hasProviderArtifactSnapshot
      ? message.providerArtifactSnapshot[kind]
      : getProviderArtifact(message.id, kind);

  Future<void> setToolEvents(
    String assistantMessageId,
    List<Map<String, dynamic>> events,
  ) => _withTemporaryAttachmentLock(assistantMessageId, () async {
    if (!_initialized) await init();
    if (_isTemporaryMessageId(assistantMessageId)) {
      _temporaryToolEvents[assistantMessageId] = List<Map<String, dynamic>>.of(
        events,
      );
      notifyListeners();
      return;
    }
    await _repo.setToolEvents(assistantMessageId, events);
    if (events.any(
      (event) =>
          browserPreviewImageFromToolEvent(event) != null ||
          chatImageAssetsFromToolEvent(event).isNotEmpty,
    )) {
      await _synchronizePersistedMessageAssetsBestEffort(assistantMessageId);
    }
    _toolEventsCache[assistantMessageId] = List<Map<String, dynamic>>.of(
      events,
    );
    notifyListeners();
  });

  Future<void> upsertToolEvent(
    String assistantMessageId, {
    required String id,
    required String name,
    required Map<String, dynamic> arguments,
    String? content,
    Map<String, dynamic>? metadata,
  }) => _withTemporaryAttachmentLock(assistantMessageId, () async {
    if (!_initialized) await init();
    final list = List<Map<String, dynamic>>.of(
      getToolEvents(assistantMessageId),
    );
    final cleanId = (id).toString();

    int idx = -1;
    // Prefer matching by a non-empty id
    if (cleanId.isNotEmpty) {
      idx = list.indexWhere((e) => (e['id']?.toString() ?? '') == cleanId);
    }
    // If no id or not found, match the first placeholder (no content) with same name
    if (idx < 0) {
      idx = list.indexWhere(
        (e) =>
            (e['name']?.toString() ?? '') == name &&
            (e['content'] == null ||
                (e['content']?.toString().isEmpty ?? true)),
      );
    }

    final record = <String, dynamic>{
      'id': cleanId,
      'name': name,
      'arguments': arguments,
      'content': content,
    };
    final existingMetadata = idx >= 0 ? list[idx]['metadata'] : null;
    if (metadata != null && metadata.isNotEmpty) {
      record['metadata'] = metadata;
    } else if (existingMetadata is Map && existingMetadata.isNotEmpty) {
      record['metadata'] = existingMetadata.cast<String, dynamic>();
    }
    if (idx >= 0) {
      list[idx] = record;
    } else {
      list.add(record);
    }
    if (_isTemporaryMessageId(assistantMessageId)) {
      _temporaryToolEvents[assistantMessageId] = list;
      notifyListeners();
      return;
    }
    await setToolEvents(assistantMessageId, list);
  });

  // Gemini thought signature persistence (per assistant message)
  String? getGeminiThoughtSignature(String assistantMessageId) =>
      getProviderArtifact(
        assistantMessageId,
        geminiThoughtSignatureArtifactKind,
      );

  Future<void> setGeminiThoughtSignature(
    String assistantMessageId,
    String signature,
  ) => setProviderArtifact(
    assistantMessageId,
    geminiThoughtSignatureArtifactKind,
    signature,
  );

  /// Moves the signature comment an earlier version left in a message's text
  /// into the artifact store, returning the text without it.
  String migrateLegacyGeminiThoughtSignature(String content, String messageId) {
    if (content.isEmpty) return content;
    final meta = extractGeminiThoughtMeta(content);
    if (meta.cleanedText == content) return content;
    if (meta.hasAny && getGeminiThoughtSignature(messageId) == null) {
      unawaited(
        setGeminiThoughtSignature(
          messageId,
          encodeGeminiThoughtSignature(
            textKey: meta.textKey,
            textValue: meta.textValue,
            imageSigs: meta.images,
          ),
        ),
      );
    }
    return meta.cleanedText;
  }

  /// The provider artifact of [kind] stored against [assistantMessageId], or
  /// null. Served from the message caches, so it is synchronous.
  String? getProviderArtifact(String assistantMessageId, String kind) {
    if (!_initialized) return null;
    return _temporaryProviderArtifacts[assistantMessageId]?[kind] ??
        _providerArtifactsCache[assistantMessageId]?[kind] ??
        _cachedMessage(assistantMessageId)?.providerArtifactSnapshot[kind];
  }

  Future<void> setProviderArtifact(
    String assistantMessageId,
    String kind,
    String payload,
  ) async {
    if (!_initialized) await init();
    if (_discardedTemporaryMessageIds.contains(assistantMessageId)) return;
    if (_isTemporaryMessageId(assistantMessageId)) {
      _temporaryProviderArtifacts.putIfAbsent(
        assistantMessageId,
        () => {},
      )[kind] = payload;
      return;
    }
    // The cache is filled before the write so a reader that runs while the
    // write is in flight (the legacy signature migration does not await it)
    // already sees the artifact.
    final artifacts = _providerArtifactsCache.putIfAbsent(
      assistantMessageId,
      () => {},
    );
    final previous = artifacts[kind];
    artifacts[kind] = payload;
    final message = _cachedMessage(assistantMessageId);
    final previousSnapshot = message?.providerArtifactSnapshot;
    message?.hydrateProviderArtifacts({...?previousSnapshot, kind: payload});
    try {
      await _repo.setProviderArtifact(assistantMessageId, kind, payload);
    } catch (_) {
      if (previous == null) {
        artifacts.remove(kind);
      } else {
        artifacts[kind] = previous;
      }
      if (previousSnapshot != null) {
        message?.hydrateProviderArtifacts(previousSnapshot);
      }
      rethrow;
    }
  }

  Future<Conversation> forkConversationAtRevision({
    required String sourceConversationId,
    required String sourceRevisionId,
    bool preserveVersions = false,
  }) async {
    if (!_initialized) await init();
    final activationOwner = _currentConversationId;
    await loadContextOperations(sourceConversationId);
    final source = _conversationsCache[sourceConversationId];
    if (source == null) throw StateError('conversation_missing');
    final forked = await _repo.forkConversationWithVersions(
      sourceId: sourceConversationId,
      preserveVersions: preserveVersions,
      targetRevisionId: sourceRevisionId,
      assistantId: source.assistantId,
    );
    if (forked == null) throw StateError('linear_fork_target_missing');
    _conversationsCache[forked.id] = forked;
    _messageOrderIds[forked.id] = List<String>.of(forked.messageIds);
    _messageCounts[forked.id] = forked.messageIds.length;
    if (!preserveVersions) await loadMessages(forked.id);
    _bumpConversationListRevision();
    _activateForkIfCurrent(forked.id, activationOwner);
    notifyListeners();
    return forked;
  }

  Future<Conversation> forkConversationFromMessages({
    required String title,
    required String? assistantId,
    required List<ChatMessage> sourceMessages,
    bool activate = true,
  }) async {
    if (!_initialized) await init();
    Map<String, dynamic> sourceExtras = const <String, dynamic>{};
    List<String>? sourceMcpServerIds;
    for (final message in sourceMessages) {
      final existing = getConversation(message.conversationId);
      if (existing != null) {
        sourceExtras = Map<String, dynamic>.from(existing.extras);
        if (ConversationMcpSettings.isOverridden(existing)) {
          sourceMcpServerIds = List<String>.of(existing.mcpServerIds);
        }
        break;
      }
    }
    return _forkSelectedMessages(
      title: title,
      assistantId: assistantId,
      sourceMessages: sourceMessages,
      sourceExtras: sourceExtras,
      sourceMcpServerIds: sourceMcpServerIds,
      activationOwner: _currentConversationId,
      activate: activate,
    );
  }

  Future<Conversation> _forkSelectedMessages({
    required String title,
    required String? assistantId,
    required List<ChatMessage> sourceMessages,
    required Map<String, dynamic> sourceExtras,
    required List<String>? sourceMcpServerIds,
    required String? activationOwner,
    bool activate = true,
    bool temporary = false,
    Future<void> Function(Conversation)? beforePublish,
  }) async {
    // Cache-only metadata belongs to temporary sources too. Capture it before
    // the first await, since explicit navigation can discard that owner.
    final cachedTools = {
      for (final message in sourceMessages)
        message.id: getToolEvents(message.id),
    };
    final cachedArtifacts = {
      for (final kind in _providerArtifactKinds)
        kind: {
          for (final message in sourceMessages)
            if (getProviderArtifact(message.id, kind) case final String payload)
              message.id: payload,
        },
    };
    final sourceId = sourceMessages.firstOrNull?.conversationId;
    final promotedFiles =
        !temporary &&
            sourceId != null &&
            sourceExtras['subagent'] is Map &&
            sourceMessages.every(
              (message) => message.conversationId == sourceId,
            )
        ? (id: sourceId, aliases: _sharedFileSessions())
        : null;
    final attachmentOwner = Object();
    final retained = _captureAttachmentReferences(sourceMessages, cachedTools);
    AttachmentFileLock.registerTransientOwner(
      attachmentOwner,
      capture: () => retained,
      active: () => false,
    );
    try {
      final sourceImageSettings = await Future.wait(
        {
          for (final message in sourceMessages) message.conversationId,
        }.map(imageContextSettings),
      );
      final uiCopies = await _captureGenUiCopies(sourceMessages);
      final persisted = Conversation(
        title: temporary
            ? nextConversationForkTitle(title, [
                for (final conversation in _conversationsCache.values)
                  conversation.title,
                for (final conversation in _draftConversations.values)
                  conversation.title,
              ])
            : title,
        assistantId: assistantId,
        extras: _extrasForNewConversation(assistantId),
      );
      if (temporary) _temporaryConversationIds.add(persisted.id);
      _unpublishedForks.add(persisted.id);
      try {
        if (temporary) {
          await _saveConversation(persisted);
        } else {
          await _repo.putForkConversation(persisted);
          _conversationsCache[persisted.id] = persisted;
        }
        await _copyConversationSettingsFrom(persisted.id, sourceExtras);
        if (sourceMcpServerIds != null) {
          await setConversationMcpServers(persisted.id, sourceMcpServerIds);
        }
        _messagesCache[persisted.id] = <ChatMessage>[];
        _messageOrderIds[persisted.id] = <String>[];
        _messageCounts[persisted.id] = 0;
        await _cloneMessagesInto(
          persisted.id,
          sourceMessages,
          uiCopies,
          cachedTools: cachedTools,
          cachedArtifacts: cachedArtifacts,
          copySessionFiles: promotedFiles == null
              ? null
              : () => _repo.copyPromotedSessionFiles(
                  sourceId: promotedFiles.id,
                  targetId: persisted.id,
                  transientFileSessions: promotedFiles.aliases,
                ),
          sourceImageSettings: ImageContextSettings(
            automatic: sourceImageSettings.singleOrNull?.automatic == true,
            historyImageLimit:
                sourceImageSettings.singleOrNull?.historyImageLimit ??
                ImageContextSettings.defaultHistoryImageLimit,
            excluded: {
              for (final settings in sourceImageSettings) ...settings.excluded,
            },
          ),
        );
        await beforePublish?.call(getConversation(persisted.id)!);
      } catch (_) {
        // This target belongs solely to the failed copy. Remove its committed
        // partial rows and caches; keep the current owner and temporary assets.
        if (temporary) {
          _discardTemporaryConversation(persisted.id);
        } else {
          await _deletePersistedConversation(persisted.id);
        }
        notifyListeners();
        rethrow;
      } finally {
        _unpublishedForks.remove(persisted.id);
      }
      if (activate) _activateForkIfCurrent(persisted.id, activationOwner);
      _enforceMessageCacheLimits();
      _bumpConversationListRevision();
      notifyListeners();
      return getConversation(persisted.id) ?? persisted;
    } finally {
      AttachmentFileLock.unregisterTransientOwner(attachmentOwner);
    }
  }

  void _activateForkIfCurrent(String targetId, String? activationOwner) {
    if (_currentConversationId != activationOwner) return;
    _discardTemporaryConversation(activationOwner);
    _currentConversationId = targetId;
  }

  Future<void> _cloneMessagesInto(
    String targetConversationId,
    List<ChatMessage> sourceMessages,
    Map<String, UiRevisionTransfer> uiCopies, {
    required Map<String, List<Map<String, dynamic>>> cachedTools,
    required Map<String, Map<String, String>> cachedArtifacts,
    required ImageContextSettings sourceImageSettings,
    Future<void> Function()? copySessionFiles,
  }) async {
    final sourceIds = [
      for (final message in sourceMessages)
        if (message.id.isNotEmpty) message.id,
    ];
    final toolEventsBySourceId = sourceIds.isEmpty
        ? const <String, List<Map<String, dynamic>>>{}
        : await _repo.getToolEventsForMessages(sourceIds);
    final artifactKinds = _providerArtifactKinds.toList();
    final artifactsBySourceId = Map<String, Map<String, String>>.fromIterables(
      artifactKinds,
      sourceIds.isEmpty
          ? artifactKinds.map((_) => const <String, String>{})
          : await Future.wait(
              artifactKinds.map(
                (kind) =>
                    _repo.getProviderArtifactsForMessages(sourceIds, kind),
              ),
            ),
    );

    final cloned = <ChatMessage>[];
    final messageIdMap = {
      for (final message in sourceMessages) message.id: const Uuid().v4(),
    };
    final retainedImageOrigins = <String>{};
    for (final message in sourceMessages) {
      final forked = ChatMessage(
        id: messageIdMap[message.id],
        quotes: [
          for (final quote in message.quotes)
            quote.withMessageId(
              messageIdMap[quote.messageId] ?? quote.messageId,
            ),
        ],
        role: message.role,
        parts: [
          for (final part in message.parts)
            if (part is ToolCallPart)
              ToolCallPart(
                remapChatImagePayload(
                  part.payloadJson,
                  messageIdMap,
                  retainedImageOrigins,
                ),
              )
            else
              part,
        ],
        timestamp: message.timestamp,
        modelId: message.modelId,
        providerId: message.providerId,
        totalTokens: message.totalTokens,
        conversationId: targetConversationId,
        isStreaming: false,
        reasoningText: message.reasoningText,
        reasoningStartAt: message.reasoningStartAt,
        reasoningFinishedAt: message.reasoningFinishedAt,
        translation: message.translation,
        reasoningSegmentsJson: message.reasoningSegmentsJson,
        promptTokens: message.promptTokens,
        completionTokens: message.completionTokens,
        cachedTokens: message.cachedTokens,
        durationMs: message.durationMs,
        firstResponseMs: message.firstResponseMs,
        firstTokenMs: message.firstTokenMs,
        reasoningTokens: message.reasoningTokens,
        cacheWriteTokens: message.cacheWriteTokens,
        finishUsage: message.finishUsage,
        requestUsages: message.requestUsages,
        requestCount: message.requestCount,
      );
      await addMessageDirectly(targetConversationId, forked);
      cloned.add(forked);
      messageIdMap[message.id] = forked.id;
      if (message.role == 'user' &&
          !isTemporaryConversation(targetConversationId)) {
        await _inheritImageOcrArtifactsBestEffort(
          fromRevisionId: message.id,
          toRevisionId: forked.id,
        );
      }
      // Tool-event / Gemini-signature rows are keyed by revision id. The
      // cloned conversation already has a complete messages+order cache, so
      // the first timeline load takes the fast path and skips
      // `_cacheMessageArtifacts`. Persist under the new ids and refresh the
      // in-memory caches so tool cards and thought signatures survive.
      final events =
          toolEventsBySourceId[message.id] ??
          cachedTools[message.id] ??
          const [];
      if (events.isNotEmpty) {
        await setToolEvents(forked.id, [
          for (final event in events)
            remapChatImageEvent(event, messageIdMap, retainedImageOrigins),
        ]);
      }
      for (final kind in _providerArtifactKinds) {
        final payload =
            artifactsBySourceId[kind]?[message.id] ??
            cachedArtifacts[kind]?[message.id];
        if (payload != null && payload.isNotEmpty) {
          await setProviderArtifact(forked.id, kind, payload);
        }
      }
    }
    final imageSettings = sourceImageSettings.remap(
      messageIdMap,
      retainedOrigins: retainedImageOrigins,
    );
    if (imageSettings.automatic ||
        imageSettings.historyImageLimit !=
            ImageContextSettings.defaultHistoryImageLimit ||
        imageSettings.excluded.isNotEmpty) {
      await setImageContextSettings(targetConversationId, imageSettings);
    }
    if (isTemporaryConversation(targetConversationId)) {
      _messagesCache[targetConversationId] = cloned;
      return;
    }
    await _repo.copyGenUiTransfer(
      sources: uiCopies,
      messageIdMap: messageIdMap,
      targetConversationId: targetConversationId,
    );
    await copySessionFiles?.call();
    // Tool overlays can shift native surface ordinals. Publish the final parts
    // and copied completion proof together, rather than retaining clone drafts.
    final refreshed = await _repo.getMessagesByIds(
      cloned.map((m) => m.id).toList(),
    );
    _messagesCache[targetConversationId] = refreshed;
    await _cacheMessageArtifacts(refreshed);
  }

  Future<ChatMessage?> appendMessageVersion({
    required String messageId,
    String content = '',
    List<MessagePart>? parts,
    List<QuoteRef>? quotes,
    DraftSubmission? draftSubmission,
    UiContextSubmission? uiContext,
    String? expectedContextState,
  }) async {
    if (!_initialized) await init();
    final temporaryOriginal = _cachedTemporaryMessage(messageId);
    if (temporaryOriginal != null) {
      final conversationId = temporaryOriginal.conversationId;
      final conversation = _draftConversations[conversationId];
      final messages = _messagesCache[conversationId];
      if (conversation == null || messages == null) return null;

      final groupId = temporaryOriginal.groupId ?? temporaryOriginal.id;
      _revokeTemporaryContext(conversationId, {
        groupId,
      }, expectedState: expectedContextState);
      final versions = messages
          .where((message) => (message.groupId ?? message.id) == groupId)
          .map((message) => message.version);
      final nextVersion = versions.isEmpty
          ? 0
          : versions.reduce((a, b) => a > b ? a : b) + 1;
      // Content-only append must keep prior attachments and TextPart slots
      // ([Text, Tool, Text] stays three parts, not a merged first TextPart).
      // Assistant body-only edits also inherit reasoning metadata so the
      // collapsed card stays toggleable on the new version.
      final preserveReasoning =
          parts == null && temporaryOriginal.role == 'assistant';
      final resolvedParts =
          parts ??
          ChatMessage.partsWithRedistributedText(
            temporaryOriginal.parts,
            content,
          );
      final newMsg = _withTemporaryUiContext(
        ChatMessage(
          role: temporaryOriginal.role,
          parts: resolvedParts,
          quotes: quotes ?? temporaryOriginal.quotes,
          conversationId: conversationId,
          modelId: temporaryOriginal.modelId,
          providerId: temporaryOriginal.providerId,
          totalTokens: null,
          isStreaming: false,
          reasoningText: preserveReasoning
              ? temporaryOriginal.reasoningText
              : null,
          reasoningStartAt: preserveReasoning
              ? temporaryOriginal.reasoningStartAt
              : null,
          reasoningFinishedAt: preserveReasoning
              ? temporaryOriginal.reasoningFinishedAt
              : null,
          reasoningSegmentsJson: preserveReasoning
              ? temporaryOriginal.reasoningSegmentsJson
              : null,
          groupId: groupId,
          version: nextVersion,
        ),
        uiContext,
      );

      final preserveArtifacts =
          parts == null && content == temporaryOriginal.content;
      final artifacts = _temporaryProviderArtifacts[messageId];
      if (artifacts != null) {
        final inherited = <String, String>{};
        for (final entry in artifacts.entries) {
          final payload =
              preserveArtifacts ||
                  entry.key == claudeThinkingRecoveryArtifactKind
              ? entry.value
              : parts == null && entry.key == claudeTurnArtifactKind
              ? editClaudeTurnText(
                  entry.value,
                  content,
                  originalContent: temporaryOriginal.content,
                )
              : null;
          if (payload != null) inherited[entry.key] = payload;
        }
        _temporaryProviderArtifacts[newMsg.id] = inherited;
      }
      if (preserveReasoning) {
        _temporaryToolEvents[newMsg.id] = getToolEvents(messageId);
      }
      messages.add(newMsg);
      conversation.messageIds.add(newMsg.id);
      conversation.versionSelections[groupId] = nextVersion;
      conversation.updatedAt = DateTime.now();
      _bumpContextRevision(conversationId);
      await loadContextOperations(conversationId, refresh: true);
      notifyListeners();
      return newMsg;
    }

    final cid = await _repo.getMessageConversationId(messageId);
    if (cid == null) return null;
    final startingRevision = contextRevision(cid);
    final result = await _repo.appendMessageVersion(
      expectedContextState: expectedContextState,
      messageId: messageId,
      content: content,
      parts: parts,
      quotes: quotes,
      draftSubmission: draftSubmission,
      uiContext: uiContext,
    );
    if (result == null) return null;
    var newMsg = result.message;
    await _cacheMessageArtifacts([newMsg]);
    if (_messageCanOwnAssets(newMsg)) {
      await _synchronizeMessageAssetsBestEffort(newMsg);
    }
    if (newMsg.role == 'user') {
      await _inheritImageOcrArtifactsBestEffort(
        fromRevisionId: messageId,
        toRevisionId: newMsg.id,
      );
    }
    // A deletion or version switch can finish while the edit's artifacts load.
    // Publish count and metadata together, from a still-current revision.
    var conversation = result.conversation;
    int count;
    while (true) {
      final revision = contextRevision(cid);
      count = await _repo.getMessageCount(cid);
      if (revision != startingRevision) {
        final currentMessage = await _repo.getMessage(newMsg.id);
        if (currentMessage == null || getConversation(cid) == null) {
          _evictMessageCaches(newMsg.id);
          return null;
        }
        final fresh = await _repo.getConversation(
          cid,
          includeMessageIds: false,
        );
        if (fresh == null) return null;
        // Removing the old anchor can move this surviving version while its
        // initial tool/artifact load is in flight.
        newMsg = currentMessage;
        await _cacheMessageArtifacts([newMsg]);
        conversation = fresh;
      }
      if (revision == contextRevision(cid)) break;
    }
    final current = getConversation(cid);
    if (current == null) return null;
    // Attachment work may outlive a sidebar archive or restore.
    _conversationsCache[cid] =
        current.archivedAtMillis == conversation.archivedAtMillis
        ? conversation
        : conversation.copyWith(extras: current.extras);
    _messageCounts[cid] = count;
    final order = _messageOrderIds[cid];
    if (order != null && !order.contains(newMsg.id)) order.add(newMsg.id);
    // Update caches
    _cacheLoadedMessages(cid, [newMsg]);
    _bumpConversationListRevision();
    _bumpContextRevision(cid);
    final publishedRevision = contextRevision(cid);
    await loadContextOperations(cid, refresh: true);
    if (publishedRevision != contextRevision(cid) &&
        !await _repo.messageExists(newMsg.id)) {
      return null;
    }
    notifyListeners();
    return newMsg;
  }

  /// Resolve image path/data-URL → content SHA-256 from current bytes.
  ///
  /// Never trusts path→hash rows alone: the same path may point at different
  /// historical assets after content replacement. Duplicate inputs are hashed
  /// once and reused.
  Future<Map<String, String>> resolveImageContentHashes(
    List<String> imagePaths,
  ) async {
    if (!_initialized) await init();
    final result = <String, String>{};
    if (imagePaths.isEmpty) return result;

    final uniquePaths = <String>{
      for (final raw in imagePaths)
        if (raw.trim().isNotEmpty) raw.trim(),
    };
    for (final path in uniquePaths) {
      try {
        if (path.startsWith('data:')) {
          result[path] = await _hashDataUrl(path);
          continue;
        }
        final fixed = SandboxPathResolver.resolveForIo(path);
        if (fixed == null) continue;
        final normalized = p.normalize(File(fixed).absolute.path);
        final file = File(normalized);
        if (await FileSystemEntity.type(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          continue;
        }
        final stat = await file.stat();
        final cached = _imageContentHashCache[file.path];
        if (cached != null &&
            cached.length == stat.size &&
            cached.mtimeMs == stat.modified.millisecondsSinceEpoch) {
          result[path] = cached.hash;
          continue;
        }
        final hash = await _assetContentHash(file);
        if (_imageContentHashCache.length >= _imageContentHashCacheMaxEntries) {
          _imageContentHashCache.clear();
        }
        _imageContentHashCache[file.path] = (
          length: stat.size,
          mtimeMs: stat.modified.millisecondsSinceEpoch,
          hash: hash,
        );
        result[path] = hash;
      } catch (_) {
        // Skip unreadable sources; caller will treat them as cache misses.
      }
    }
    return result;
  }

  static Future<String> _hashDataUrl(String dataUrl) {
    return Isolate.run(() {
      final comma = dataUrl.indexOf(',');
      if (comma < 0) {
        return sha256.convert(utf8.encode(dataUrl)).toString();
      }
      final meta = dataUrl.substring(0, comma).toLowerCase();
      final payload = dataUrl.substring(comma + 1);
      if (meta.contains(';base64')) {
        return sha256.convert(base64Decode(payload)).toString();
      }
      return sha256.convert(utf8.encode(Uri.decodeFull(payload))).toString();
    });
  }

  Future<Map<String, Map<String, String>>> getImageOcrArtifacts(
    Iterable<String> revisionIds,
  ) async {
    if (!_initialized) await init();
    final ids = revisionIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty && !_isTemporaryMessageId(id))
        .toList(growable: false);
    if (ids.isEmpty) return const {};
    try {
      return await _repo.getImageOcrArtifacts(ids);
    } catch (error) {
      debugPrint('OCR artifact load failed: $error');
      return const {};
    }
  }

  Future<void> upsertImageOcrArtifactItems(
    String revisionId,
    Map<String, String> items,
  ) async {
    if (!_initialized) await init();
    if (_isTemporaryMessageId(revisionId) || items.isEmpty) return;
    try {
      await _repo.upsertImageOcrArtifactItems(
        revisionId: revisionId,
        items: items,
      );
    } catch (error) {
      debugPrint('OCR artifact persist failed: $error');
    }
  }

  Future<void> _inheritImageOcrArtifactsBestEffort({
    required String fromRevisionId,
    required String toRevisionId,
  }) async {
    if (_isTemporaryMessageId(toRevisionId)) return;
    try {
      var hashes = await _repo.getMessageImageContentHashes(toRevisionId);
      if (hashes.isEmpty) {
        final message = await _repo.getMessage(toRevisionId);
        if (message == null) return;
        final paths = _extractOcrImageSourcesFromMessage(message);
        if (paths.isEmpty) return;
        hashes = (await resolveImageContentHashes(paths)).values.toSet();
      }
      if (hashes.isEmpty) return;
      await _repo.inheritImageOcrArtifacts(
        fromRevisionId: fromRevisionId,
        toRevisionId: toRevisionId,
        retainedContentHashes: hashes,
      );
    } catch (error) {
      debugPrint('OCR artifact inherit failed: $error');
    }
  }

  Map<String, int> getVersionSelections(String conversationId) {
    return Map<String, int>.from(
      (_draftConversations[conversationId] ??
                  _conversationsCache[conversationId])
              ?.versionSelections ??
          const <String, int>{},
    );
  }

  Future<void> setSelectedVersion(
    String conversationId,
    String groupId,
    int version, {
    String? expectedContextState,
  }) async {
    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      _revokeTemporaryContext(conversationId, {
        groupId,
      }, expectedState: expectedContextState);
      draft.versionSelections[groupId] = version;
      draft.updatedAt = DateTime.now();
      _bumpContextRevision(conversationId);
      await loadContextOperations(conversationId, refresh: true);
      notifyListeners();
      return;
    }
    if (!await _repo.messageVersionExists(conversationId, groupId, version)) {
      throw StateError('message_version_missing');
    }
    final conversation = await _repo.setSelectedVersion(
      expectedContextState: expectedContextState,
      conversationId: conversationId,
      groupId: groupId,
      version: version,
    );
    if (conversation == null) return;
    _conversationsCache[conversationId] = conversation;
    _bumpConversationListRevision();
    _bumpContextRevision(conversationId);
    await loadContextOperations(conversationId, refresh: true);
    notifyListeners();
  }

  Future<void> clearSelectedVersion(
    String conversationId,
    String groupId,
  ) async {
    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      _revokeTemporaryContext(conversationId, {groupId});
      draft.versionSelections.remove(groupId);
      draft.updatedAt = DateTime.now();
      _bumpContextRevision(conversationId);
      await loadContextOperations(conversationId, refresh: true);
      notifyListeners();
      return;
    }
    final conversation = await _repo.setSelectedVersion(
      conversationId: conversationId,
      groupId: groupId,
      version: null,
    );
    if (conversation == null) return;
    _conversationsCache[conversationId] = conversation;
    _bumpConversationListRevision();
    _bumpContextRevision(conversationId);
    await loadContextOperations(conversationId, refresh: true);
    notifyListeners();
  }

  /// Sets or clears this conversation's model override.
  ///
  /// Passing null for both clears it, so the conversation follows the
  /// assistant's model again, then the global default. Returns the updated
  /// conversation so the caller can push it into the UI's own copy.
  Future<Conversation?> setConversationModel(
    String conversationId, {
    String? providerKey,
    String? modelId,
  }) async {
    if (!_initialized) await init();
    final resolvedProvider = (providerKey ?? '').isEmpty ? null : providerKey;
    final resolvedModel = (modelId ?? '').isEmpty ? null : modelId;
    // Half a pair would silently fall through to the assistant; keep the two
    // columns in lockstep.
    final provider = resolvedModel == null ? null : resolvedProvider;
    final model = resolvedProvider == null ? null : resolvedModel;

    final draft = _draftConversations[conversationId];
    if (draft != null) {
      if (draft.chatModelProvider == provider && draft.chatModelId == model) {
        return draft;
      }
      draft.chatModelProvider = provider;
      draft.chatModelId = model;
      draft.updatedAt = DateTime.now();
      _bumpContextRevision(conversationId);
      notifyListeners();
      return draft;
    }

    final edited = await _editConversation(
      conversationId,
      (current) {
        current.chatModelProvider = provider;
        current.chatModelId = model;
      },
      skipIf: (current) =>
          current.chatModelProvider == provider && current.chatModelId == model,
    );
    if (edited == null) return _conversationsCache[conversationId];
    _bumpContextRevision(conversationId);
    notifyListeners();
    return edited;
  }

  /// Include unopened chats, in-memory drafts and selections pending a SQLite write.
  Future<Set<String>> conversationIdsUsingModel({
    required String providerKey,
    String? modelId,
  }) async {
    if (!_initialized) await init();
    final ids = await _repo.conversationIdsUsingModel(
      providerKey: providerKey,
      modelId: modelId,
    );
    void include(Conversation conversation) {
      if (conversation.chatModelProvider == providerKey &&
          (modelId == null || conversation.chatModelId == modelId)) {
        ids.add(conversation.id);
      } else {
        ids.remove(conversation.id);
      }
    }

    _conversationsCache.values.forEach(include);
    _draftConversations.values.forEach(include);
    return ids;
  }

  /// Clears the model override on every conversation pointing at a provider or
  /// model that no longer exists.
  Future<void> clearConversationModelOverrides({
    required String providerKey,
    String? modelId,
  }) async {
    if (!_initialized) await init();
    final changed = await _repo.clearConversationModelOverrides(
      providerKey: providerKey,
      modelId: modelId,
    );
    var touchedCache = false;
    for (final conversation in _conversationsCache.values) {
      if (conversation.chatModelProvider != providerKey) continue;
      if (modelId != null && conversation.chatModelId != modelId) continue;
      conversation.chatModelProvider = null;
      conversation.chatModelId = null;
      _bumpContextRevision(conversation.id);
      touchedCache = true;
    }
    for (final draft in _draftConversations.values) {
      if (draft.chatModelProvider != providerKey) continue;
      if (modelId != null && draft.chatModelId != modelId) continue;
      draft.chatModelProvider = null;
      draft.chatModelId = null;
      _bumpContextRevision(draft.id);
      touchedCache = true;
    }
    if (changed > 0 || touchedCache) notifyListeners();
  }

  Future<void> deleteMessage(String messageId) async {
    if (!_initialized) return;

    final conversationId = await _repo.getMessageConversationId(messageId);
    if (conversationId == null) {
      final message = _cachedTemporaryMessage(messageId);
      if (message == null) return;
      _revokeTemporaryContext(
        message.conversationId,
        {ContextHistory.group(message)},
        removedGroups:
            (_messagesCache[message.conversationId] ?? []).any(
              (other) =>
                  other.id != messageId &&
                  ContextHistory.group(other) == ContextHistory.group(message),
            )
            ? {}
            : {ContextHistory.group(message)},
      );
      final conversation = _draftConversations[message.conversationId];
      conversation?.messageIds.remove(messageId);
      conversation?.chatSuggestions = const <String>[];
      final messages = _messagesCache[message.conversationId];
      messages?.removeWhere((m) => m.id == messageId);
      _temporaryToolEvents.remove(messageId);
      _temporaryProviderArtifacts.remove(messageId);
      _bumpContextRevision(message.conversationId);
      await loadContextOperations(message.conversationId, refresh: true);
      notifyListeners();
      return;
    }
    final conversation = _conversationsCache[conversationId];
    if (conversation == null) return;
    await deleteMessages(
      conversationId: conversation.id,
      messageIds: {messageId},
      versionSelectionChanges: const {},
    );
  }

  Future<bool> canDeleteOtherVersions(
    String conversationId,
    String retainedMessageId,
    Set<String> messageIds,
  ) {
    if (_temporaryConversationIds.contains(conversationId)) {
      return Future.value(
        _canDeleteOtherTemporaryVersions(
          conversationId,
          retainedMessageId,
          messageIds,
        ),
      );
    }
    return _repo.canDeleteOtherVersions(
      conversationId,
      retainedMessageId,
      messageIds,
    );
  }

  bool _canDeleteOtherTemporaryVersions(
    String conversationId,
    String retainedMessageId,
    Set<String> messageIds,
  ) {
    if (messageIds.isEmpty || messageIds.contains(retainedMessageId)) {
      return false;
    }
    final page = _loadTemporaryTimelinePage(
      conversationId,
      aroundRevisionId: retainedMessageId,
      fromStart: false,
      limit: 1,
    );
    final slot = page?.slots.singleOrNull?.identity;
    if (slot == null ||
        slot.revisionId != retainedMessageId ||
        slot.versionCount != messageIds.length + 1) {
      return false;
    }
    return getMessagesForGroups(conversationId, {slot.slotId}).every(
      (version) =>
          version.id == retainedMessageId || messageIds.contains(version.id),
    );
  }

  /// A null [versionSelectionChanges] chooses the survivor from the current
  /// stored selection. A changed [expectedGroupRevisionIds] returns no IDs.
  Future<Set<String>> deleteMessages({
    required String conversationId,
    required Set<String> messageIds,
    required Map<String, int?>? versionSelectionChanges,
    Set<String>? expectedGroupRevisionIds,
    String? retainedMessageId,
    String? expectedContextState,
  }) async {
    if (!_initialized || messageIds.isEmpty) return const <String>{};
    if (_temporaryConversationIds.contains(conversationId)) {
      final conversation = _draftConversations[conversationId];
      final messages = _messagesCache[conversationId];
      if (conversation == null || messages == null) return const <String>{};
      final deletedIds = messages
          .where((message) => messageIds.contains(message.id))
          .map((message) => message.id)
          .toSet();
      if (deletedIds.isEmpty) return const <String>{};
      var changes = versionSelectionChanges;
      if (expectedGroupRevisionIds != null || changes == null) {
        final groups = {
          for (final message in messages)
            if (deletedIds.contains(message.id)) ContextHistory.group(message),
        };
        final versions = getMessagesForGroups(conversationId, groups);
        if (expectedGroupRevisionIds != null &&
            (versions.length != expectedGroupRevisionIds.length ||
                versions.any(
                  (m) => !expectedGroupRevisionIds.contains(m.id),
                ))) {
          return const {};
        }
        if (changes == null) {
          final byGroup = <String, List<ChatMessage>>{};
          for (final m in versions) {
            byGroup.putIfAbsent(ContextHistory.group(m), () => []).add(m);
          }
          changes = {
            for (final group in byGroup.entries)
              group.key: nextMessageVersionAfterDeletion(
                versionsBefore: group.value,
                deletedMessageIds: deletedIds,
                oldSelection: conversation.versionSelections[group.key],
              ),
          };
        }
      }
      if (retainedMessageId != null &&
          !_canDeleteOtherTemporaryVersions(
            conversationId,
            retainedMessageId,
            messageIds,
          )) {
        return const {};
      }
      final removedGroups = <String>{};
      final survivingGroups = <String>{};
      if (retainedMessageId == null) {
        for (final message in messages) {
          final groups = deletedIds.contains(message.id)
              ? removedGroups
              : survivingGroups;
          groups.add(ContextHistory.group(message));
        }
      }
      _revokeTemporaryContext(
        conversationId,
        {...removedGroups, ...changes.keys},
        expectedState: expectedContextState,
        removedGroups: removedGroups.difference(survivingGroups),
      );
      final stopped = beforeRemovingSubtask?.call(
        conversationId,
        messages: deletedIds,
      );
      // Persistent groups keep their earliest message order when the anchor
      // is deleted. Keep the same slot in the temporary conversation's lists.
      if (retainedMessageId != null) {
        final retainedIndex = messages.indexWhere(
          (message) => message.id == retainedMessageId,
        );
        final anchor = messages.indexWhere(
          (message) => deletedIds.contains(message.id),
        );
        if (anchor < retainedIndex) {
          messages.insert(anchor, messages.removeAt(retainedIndex));
        }
      }
      messages.removeWhere((message) => deletedIds.contains(message.id));
      conversation.messageIds
        ..clear()
        ..addAll(messages.map((message) => message.id));
      if (retainedMessageId == null) {
        conversation.chatSuggestions = const <String>[];
      }
      for (final entry in changes.entries) {
        final version = entry.value;
        if (version == null) {
          conversation.versionSelections.remove(entry.key);
        } else {
          conversation.versionSelections[entry.key] = version;
        }
      }
      conversation.updatedAt = DateTime.now();
      for (final child in subtasksFor(conversationId)) {
        if (deletedIds.contains(child.subagent!['message'])) {
          _discardTemporaryConversation(child.id);
        }
      }
      for (final id in deletedIds) {
        _temporaryToolEvents.remove(id);
        _temporaryProviderArtifacts.remove(id);
      }
      _bumpContextRevision(conversationId);
      await loadContextOperations(conversationId, refresh: true);
      notifyListeners();
      await stopped;
      return Set<String>.unmodifiable(deletedIds);
    }
    await beforeRemovingSubtask?.call(conversationId, messages: messageIds);
    final result = await _repo.deleteMessages(
      expectedContextState: expectedContextState,
      includeMessageIds: false,
      expectedGroupRevisionIds: expectedGroupRevisionIds,
      conversationId: conversationId,
      messageIds: messageIds,
      versionSelectionChanges: versionSelectionChanges,
      retainedMessageId: retainedMessageId,
    );
    if (result == null) return const <String>{};

    final deletedIds = <String>{};
    for (final message in result.messages) {
      deletedIds.add(message.id);
      _evictMessageCaches(message.id);
    }
    for (final child in subtasksFor(conversationId)) {
      if (deletedIds.contains(child.subagent!['message'])) {
        _forgetDeletedConversation(child.id);
      }
    }
    _messagesCache.remove(conversationId);
    _firstGroupIndicesCache.remove(conversationId);
    _messageCounts.remove(conversationId);
    final order = _messageOrderIds[conversationId];
    if (order != null) {
      final replacements = result.anchorReplacements;
      final moved = <String>{};
      var write = 0;
      for (final id in order) {
        if (replacements[id] case final replacement?) {
          order[write++] = replacement;
          // The old anchor always precedes the sibling it promotes. A reader
          // may already have installed the post-commit order without it.
          moved.add(replacement);
        } else if (!deletedIds.contains(id) && !moved.contains(id)) {
          order[write++] = id;
        }
      }
      order.length = write;
      _messageCounts[conversationId] = write;
    }
    _conversationsCache[conversationId] = result.conversation;
    _bumpConversationListRevision();
    _bumpContextRevision(conversationId);
    final count = await resolveMessageCount(conversationId);
    if (count == 0 && _messageCounts[conversationId] == 0) {
      _messageOrderIds.putIfAbsent(conversationId, () => <String>[]);
    }
    await loadContextOperations(conversationId, refresh: true);
    notifyListeners();
    await runAssetMaintenance();
    return Set<String>.unmodifiable(deletedIds);
  }

  void setCurrentConversation(String? id) {
    if (_unpublishedForks.contains(id) || (id != null && isArchived(id))) {
      return;
    }
    if (id != _currentConversationId) {
      _discardTemporaryConversation(_currentConversationId);
    }
    _currentConversationId = id;
    _enforceMessageCacheLimits();
    notifyListeners();
  }

  Future<void> clearAllData({bool deleteUploads = true}) =>
      _replaceData(() async {
        await _repo.composerDrafts.overwrite(_repo.clearAllData);
        await _contextCompression?.restore();
        for (final id in _temporaryConversationIds) {
          _rememberDiscardedTemporaryConversation(id);
        }
        _messagesCache.clear();
        _invalidateSubtaskIndex();
        _conversationsCache.clear();
        _draftConversations.clear();
        _temporaryConversationIds.clear();
        _temporaryImageSettings.clear();
        _temporaryCompressionSettings.clear();
        _temporaryToolEvents.clear();
        _temporaryProviderArtifacts.clear();
        _toolEventsCache.clear();
        _providerArtifactsCache.clear();
        _messageCounts.clear();
        _messageOrderIds.clear();
        _firstGroupIndicesCache.clear();
        _currentConversationId = null;
        for (final id in {
          ..._contextRevisionNotifiers.keys,
          ..._compressionHistoryRevisionNotifiers.keys,
        }) {
          _forgetContextRevision(id);
        }
        _contextRevisions.clear();
        _compressionHistoryRevisions.clear();
        _resetContextPreviewCaches();
        if (deleteUploads) await _deleteUploadDirectory();
        _bumpConversationListRevision();
        notifyListeners();
      });

  Future<void> _deleteUploadDirectory() =>
      AttachmentFileLock.synchronized(() async {
        final uploadDir = await AppDirectories.getUploadDirectory();
        if (await uploadDir.exists()) await uploadDir.delete(recursive: true);
      });

  // Uploads stats: count and total size of files under app documents/upload
  Future<UploadStats> getUploadStats() async {
    try {
      final uploadDir = await AppDirectories.getUploadDirectory();
      if (!await uploadDir.exists()) {
        return const UploadStats(fileCount: 0, totalBytes: 0);
      }
      int count = 0;
      int bytes = 0;
      final entries = uploadDir.listSync(recursive: true, followLinks: false);
      for (final ent in entries) {
        if (ent is File) {
          count += 1;
          try {
            bytes += await ent.length();
          } catch (_) {}
        }
      }
      return UploadStats(fileCount: count, totalBytes: bytes);
    } catch (_) {
      return const UploadStats(fileCount: 0, totalBytes: 0);
    }
  }

  // Move an existing conversation to a different assistant.
  // If the conversation is still a draft, update it in memory;
  // otherwise persist the assistantId change and updatedAt.
  Future<bool> moveConversationToAssistant({
    required String conversationId,
    required String assistantId,
  }) {
    return _moveConversationToAssistantInternal(
      conversationId: conversationId,
      assistantId: assistantId,
      notify: true,
    );
  }

  Future<bool> _moveConversationToAssistantInternal({
    required String conversationId,
    required String assistantId,
    bool notify = true,
  }) async {
    if (!_initialized) await init();
    if (_draftConversations.containsKey(conversationId)) {
      final draft = _draftConversations[conversationId]!;
      if (draft.assistantId == assistantId) {
        if (notify) notifyListeners();
        return true;
      }
      if (!await _repo.composerDrafts.moveAssistant(
        conversationId,
        assistantId,
      )) {
        return false;
      }
      _draftConversations[conversationId] = draft.copyWith(
        assistantId: assistantId,
        updatedAt: DateTime.now(),
        extras: ToolPermissionMode.withoutGrant(draft.extras),
      );
      _bumpContextRevision(conversationId);
      if (notify) notifyListeners();
      return true;
    }
    final c = _conversationsCache[conversationId];
    if (c == null) return false;
    if (c.assistantId == assistantId) return true;
    final updatedAt = DateTime.now();
    final moved = await _repo.composerDrafts.moveAssistant(
      conversationId,
      assistantId,
      moveConversation: () => _repo.moveConversationToAssistant(
        conversationId: conversationId,
        assistantId: assistantId,
        updatedAt: updatedAt,
      ),
    );
    final current = _conversationsCache[conversationId];
    if (!moved || current == null) return false;
    _conversationsCache[conversationId] = current.copyWith(
      assistantId: assistantId,
      updatedAt: updatedAt,
      clearInjectedMemoryHash: true,
      extras: ToolPermissionMode.withoutGrant(current.extras),
    );
    _bumpContextRevision(conversationId);
    if (notify) {
      _bumpConversationListRevision();
      notifyListeners();
    }
    return true;
  }

  /// Moves each conversation to [assistantId]. Items already on that assistant
  /// are skipped. Returns how many actually moved. Notifies and bumps at most
  /// once. Active-generation rejections are not counted.
  Future<int> moveConversationsToAssistant({
    required Iterable<String> conversationIds,
    required String assistantId,
  }) async {
    if (!_initialized) await init();

    var n = 0;
    final seen = <String>{};
    for (final id in conversationIds) {
      if (id.isEmpty || !seen.add(id)) continue;
      final conversation = _draftConversations[id] ?? _conversationsCache[id];
      if (conversation == null) continue;
      if (conversation.assistantId == assistantId) continue;
      if (await _moveConversationToAssistantInternal(
        conversationId: id,
        assistantId: assistantId,
        notify: false,
      )) {
        n++;
      }
    }
    if (n == 0) return 0;
    _bumpConversationListRevision();
    notifyListeners();
    return n;
  }
}

Future<ChatDatabaseSnapshotInfo> _createBackupSnapshotIsolate(
  BackupIsolateContext ctx,
  List<String> paths,
) {
  ctx.reportProgress(
    const BackupProgress(
      phase: BackupPhase.snapshottingDatabase,
      processed: 0,
      cancellable: true,
    ),
  );
  ctx.throwIfCancelled();
  return ChatDatabaseRepository.createConsistentSnapshot(
    sourceFile: File(paths[0]),
    destinationFile: File(paths[1]),
    registerSourceHandle: ctx.registerSqliteInterruptHandle,
    waitForSourceCloseAck: ctx.waitForSqliteCloseAck,
  );
}

class UploadStats {
  final int fileCount;
  final int totalBytes;
  const UploadStats({required this.fileCount, required this.totalBytes});
}

final class ActiveTimelineSlot {
  const ActiveTimelineSlot({
    required this.slotId,
    required this.revisionId,
    required this.parentRevisionId,
    required this.role,
    required this.createdAt,
    required this.updatedAt,
    required this.finalizedAt,
    required this.versionCount,
    required this.logicalIndex,
  });

  final String slotId;
  final String revisionId;
  final String? parentRevisionId;
  final String role;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? finalizedAt;
  final int versionCount;
  final int logicalIndex;
}

/// Restore a missing published file only from the upload that its own chat
/// part names, with the size recorded at generation. Keep the upload until
/// both a byte comparison and a live ownership check have succeeded.
Future<Set<String>> _prepareCreationOriginals(
  (String, Map<String, CreationOriginal>) input,
) async {
  final (root, candidates) = input;
  final prepared = <String>{};
  final realRoot = await Directory(root).resolveSymbolicLinks();
  for (final entry in candidates.entries) {
    final original = entry.value;
    if (KelivoFileUri.generationImageItemId(original.uri) == null) continue;
    final existing = await SandboxPathResolver.managedFile(
      original.uri,
      contentRoot: root,
    );
    if (existing != null && await existing.length() == original.bytes) {
      prepared.add(entry.key);
      continue;
    }
    if (KelivoFileUri.decodeToSegments(entry.key)?.first != 'upload') continue;
    final old = await SandboxPathResolver.managedFile(
      entry.key,
      contentRoot: root,
    );
    final path = KelivoFileUri.resolveToAbsolute(original.uri, root: root)!;
    if (old == null ||
        await old.length() != original.bytes ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      continue;
    }
    final target = File(path);
    final temporary = File('$path.${const Uuid().v4()}.part');
    try {
      // Only create folders underneath the live root, with no link components.
      var parent = Directory(root);
      final segments = KelivoFileUri.decodeToSegments(original.uri)!;
      for (final component in segments.take(segments.length - 1)) {
        parent = Directory(p.join(parent.path, component));
        await parent.create();
        if (!p.equals(
          await parent.resolveSymbolicLinks(),
          p.join(realRoot, p.relative(parent.path, from: root)),
        )) {
          throw const FileSystemException('Invalid original image directory');
        }
      }
      await old.copy(temporary.path);
      if (await temporary.length() != original.bytes) continue;
      final output = await temporary.open(mode: FileMode.append);
      try {
        await output.flush();
      } finally {
        await output.close();
      }
      await temporary.rename(target.path);
      prepared.add(entry.key);
    } on FileSystemException {
      // An unavailable drive or missing source can be retried on another launch.
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }
  return prepared;
}

Future<CreationCopyCheck> _identicalCreationCopies(
  (String, Map<String, String>) input,
) async {
  final (root, copies) = input;
  final targets = <String>{}, retry = <String>{};
  for (final entry in copies.entries) {
    try {
      final a = await SandboxPathResolver.managedFile(
        entry.key,
        contentRoot: root,
      );
      final b = await SandboxPathResolver.managedFile(
        entry.value,
        contentRoot: root,
      );
      if (a == null) {
        final path = KelivoFileUri.resolveToAbsolute(entry.key, root: root);
        if (path != null &&
            await FileSystemEntity.type(path, followLinks: false) ==
                FileSystemEntityType.file) {
          retry.add(entry.key);
        }
        continue;
      }
      if (b == null) {
        retry.add(entry.key);
        continue;
      }
      if (await a.length() != await b.length()) continue;
      if (await sha256.bind(a.openRead()).first ==
          await sha256.bind(b.openRead()).first) {
        targets.add(entry.key);
      }
    } on FileSystemException {
      retry.add(entry.key);
    }
  }
  return (identical: targets, retry: retry);
}
