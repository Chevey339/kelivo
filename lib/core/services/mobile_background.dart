import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';
import '../models/mobile_background_settings.dart';
import '../providers/settings_provider.dart';
import 'notification_service.dart';
import 'workspace/tool_run_registry.dart';

enum BackgroundTaskPhase { requesting, generating, thinking, tool, retrying }

enum BackgroundTaskOutcome { completed, failed, cancelled, interrupted }

class MobileBackgroundStatus {
  const MobileBackgroundStatus([this.values = const {}]);

  final Map<String, dynamic> values;
  bool flag(String key) => values[key] == true;
  String text(String key) => values[key]?.toString() ?? '';
}

class _BackgroundTask {
  _BackgroundTask({
    required this.id,
    required this.conversationId,
    required this.title,
    required this.cancel,
    required this.startedAt,
    required this.scheduled,
    this.continuedProgress,
    this.continuedFrom,
    this.scheduledNotify = true,
    this.scheduledPreview = true,
    this.keepAliveOnly = false,
  });

  final String id;
  final String conversationId;
  final String title;
  final Future<void> Function() cancel;
  final DateTime startedAt;
  final bool scheduled;
  final bool scheduledNotify, scheduledPreview;
  final bool keepAliveOnly;
  // Only foreground chat turns and their child agents can participate in
  // iOS continued processing. Count actual stream and tool updates, including
  // when token counts and tool names are hidden by privacy mode.
  int? continuedProgress;
  final String? continuedFrom;
  BackgroundTaskPhase phase = BackgroundTaskPhase.requesting;
  String toolName = '';
  int tokens = 0;
  bool interrupted = false;
}

/// Owns task identities for both platforms. Native code receives whole snapshots
/// on one serial channel; a late update/finish cannot resurrect a removed run.
class MobileBackgroundCoordinator extends ChangeNotifier
    with WidgetsBindingObserver {
  MobileBackgroundCoordinator({
    TargetPlatform? platform,
    MethodChannel? channel,
    ChatCompletionNotificationSender? notificationSender,
  }) : platform = platform ?? defaultTargetPlatform,
       _channel = channel ?? const MethodChannel('app.mobile_background'),
       _notificationSender =
           notificationSender ?? NotificationService.showChatCompleted;

  static final instance = MobileBackgroundCoordinator();
  final TargetPlatform platform;
  final MethodChannel _channel;
  final ChatCompletionNotificationSender _notificationSender;
  final Map<String, _BackgroundTask> _tasks = {};
  final _continuedBatches = <String, Future<void> Function()>{};
  MobileBackgroundSettings _settings = const MobileBackgroundSettings();
  MobileBackgroundSettings get settings => _settings;
  MobileBackgroundStatus status = const MobileBackgroundStatus();
  String? lastError;
  AppLocalizations? _l10n;
  int? _overlayProgressColor;
  bool _initialized = false;
  bool _foreground = true;
  bool get isForeground => _foreground;
  bool get supported =>
      !kIsWeb &&
      (platform == TargetPlatform.android || platform == TargetPlatform.iOS);
  String? Function()? visibleConversation;
  Future<void> Function()? pauseSpeech;
  Future<void>? _tail;
  Timer? _updateTimer;
  int _revision = 0;

  @visibleForTesting
  Set<String> get activeTaskIds => Set.unmodifiable(_tasks.keys);

  bool wasInterrupted(String id) => _tasks[id]?.interrupted == true;

  bool isActive(String id) => _tasks.containsKey(id);

  bool get continuedProcessingEnabled =>
      platform == TargetPlatform.iOS && _settings.continuedProcessingEnabled;

  /// Bind only the shell call made by this turn. ToolRun already coalesces
  /// stdout/stderr notifications, and update() limits native snapshots.
  VoidCallback? watchShell(
    ToolRunRegistry registry,
    String conversationId,
    String callId,
    String id,
  ) {
    bool enabled() =>
        continuedProcessingEnabled && _tasks[id]?.continuedProgress != null;
    if (!enabled()) return null;
    ToolRun? run;
    void progress() {
      if (run?.status != ToolRunStatus.running || !enabled()) {
        run?.removeListener(progress);
      } else if (_updateTimer == null) {
        update(id, phase: BackgroundTaskPhase.tool, toolName: 'shell');
      }
    }

    void started() {
      run = registry.of(callId, conversationId: conversationId);
      if (run == null) return;
      registry.removeListener(started);
      run!.addListener(progress);
    }

    registry.addListener(started);
    return () {
      registry.removeListener(started);
      run?.removeListener(progress);
    };
  }

  // A delegated batch outlives its parent turn. Keep the system grant through
  // queued child handoffs and the start of the automatic parent report.
  VoidCallback? continueBatch(
    String? parentRunId,
    String batchId,
    Future<void> Function() cancel,
  ) {
    if (!continuedProcessingEnabled ||
        (parentRunId == null
            ? !_foreground
            : _tasks[parentRunId]?.continuedProgress == null)) {
      return null;
    }
    _continuedBatches[batchId] = cancel;
    unawaited(_sync());
    return () {
      _continuedBatches.remove(batchId);
      unawaited(_sync());
    };
  }

  /// Mobile posts its usual completion when the parent finishes its reply.
  Future<void> notifyDesktopSubagentReport({
    required String conversationId,
    required String title,
    required MobileBackgroundSettings settings,
    required AppLocalizations l10n,
  }) async {
    if (kIsWeb ||
        !const {
          TargetPlatform.macOS,
          TargetPlatform.windows,
          TargetPlatform.linux,
        }.contains(platform) ||
        !settings.notificationsEnabled ||
        (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
            visibleConversation?.call() == conversationId)) {
      return;
    }
    await _notificationSender(
      conversationId: conversationId,
      title: settings.privacyMode || title.trim().isEmpty
          ? l10n.backgroundTaskTitle
          : title,
      body: l10n.subagentReportReady,
    );
  }

  Future<void> initialize() async {
    if (!supported || _initialized) return;
    _initialized = true;
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _channel.setMethodCallHandler(_handleNativeCall);
    await _enqueue(() async {
      final pending = await _channel.invokeMethod<String>(
        'takePendingConversation',
      );
      if (pending != null) NotificationService.openConversation(pending);
    });
  }

  /// Settings can finish loading after the last frame before going background.
  /// Read them after loading, without requiring another widget rebuild.
  Future<void> configureFromSettings(
    SettingsProvider settings,
    AppLocalizations l10n, {
    Color? overlayProgressColor,
  }) async {
    await settings.loaded;
    await configure(
      settings.mobileBackground,
      l10n,
      overlayProgressColor: overlayProgressColor,
    );
  }

  Future<void> configure(
    MobileBackgroundSettings settings,
    AppLocalizations l10n, {
    Color? overlayProgressColor,
  }) async {
    // Settings-only updates retain the latest resolved Flutter theme color.
    final progressColor =
        overlayProgressColor?.toARGB32() ?? _overlayProgressColor;
    final changed =
        jsonEncode(_settings.toJson()) != jsonEncode(settings.toJson()) ||
        _l10n?.localeName != l10n.localeName ||
        _overlayProgressColor != progressColor;
    _settings = settings;
    _l10n = l10n;
    _overlayProgressColor = progressColor;
    await initialize();
    if (changed) {
      if (platform == TargetPlatform.iOS &&
          !_foreground &&
          !settings.backgroundSpeechEnabled) {
        await pauseSpeech?.call();
      }
      await _sync();
    }
  }

  Future<void> start({
    required String id,
    required String conversationId,
    required String title,
    required Future<void> Function() cancel,
    bool scheduled = false,
    bool scheduledNotify = true,
    bool scheduledPreview = true,
    bool keepAliveOnly = false,
    String? continuedFrom,
  }) async {
    if (!supported || _tasks.containsKey(id)) return;
    final canContinue =
        platform == TargetPlatform.iOS &&
        !scheduled &&
        conversationId.isNotEmpty &&
        (continuedFrom != null
            ? _continuedBatches.containsKey(continuedFrom) ||
                  _tasks[continuedFrom]?.continuedProgress != null
            : !keepAliveOnly && _foreground);
    _tasks[id] = _BackgroundTask(
      id: id,
      conversationId: conversationId,
      title: title,
      cancel: cancel,
      startedAt: DateTime.now(),
      scheduled: scheduled,
      scheduledNotify: scheduledNotify,
      scheduledPreview: scheduledPreview,
      keepAliveOnly: keepAliveOnly,
      continuedProgress: canContinue ? 0 : null,
      continuedFrom: continuedFrom,
    );
    await initialize();
    await _sync();
  }

  void update(
    String id, {
    required BackgroundTaskPhase phase,
    int? tokens,
    String toolName = '',
  }) {
    final task = _tasks[id];
    if (task == null) return;
    task.phase = phase;
    task.toolName = toolName;
    if (task.continuedProgress case final progress?) {
      task.continuedProgress = progress + 1;
    }
    if (tokens != null) task.tokens = tokens;
    _updateTimer ??= Timer(const Duration(milliseconds: 500), () {
      _updateTimer = null;
      unawaited(_sync());
    });
  }

  Future<void> finish(
    String id,
    BackgroundTaskOutcome outcome, {
    bool resultPersisted = true,
    String? replyPreview,
  }) async {
    final task = _tasks.remove(id);
    if (task == null) return;
    if (task.interrupted) outcome = BackgroundTaskOutcome.interrupted;
    _cancelUpdateTimer();
    final snapshot = _snapshot(
      terminal: task.keepAliveOnly
          ? null
          : {
              ..._taskMap(task),
              'outcome': outcome.name,
              'detail': _outcomeText(outcome),
              'finishedAt': DateTime.now().millisecondsSinceEpoch,
            },
    );
    await _enqueue(() async {
      final l10n = _l10n;
      if (!task.keepAliveOnly &&
          resultPersisted &&
          (task.scheduled
              ? task.scheduledNotify
              : _settings.notificationsEnabled) &&
          outcome != BackgroundTaskOutcome.cancelled &&
          !(_foreground &&
              visibleConversation?.call() == task.conversationId)) {
        try {
          await _notificationSender(
            conversationId: task.conversationId,
            title: _settings.privacyMode || task.title.trim().isEmpty
                ? (l10n?.backgroundTaskTitle ?? 'Kelivo')
                : task.title,
            body:
                task.scheduled &&
                    task.scheduledPreview &&
                    !_settings.privacyMode &&
                    outcome == BackgroundTaskOutcome.completed &&
                    replyPreview?.trim().isNotEmpty == true
                ? replyPreview!.trim().characters.take(200).toString()
                : _outcomeText(outcome),
          );
        } catch (error) {
          _recordError(error);
        }
      }
      // Earlier queued updates retain their active-task snapshot, so they
      // cannot release the iOS assertion before this notification is posted.
      await _sendSnapshot(snapshot);
    });
  }

  String _outcomeText(BackgroundTaskOutcome outcome) => switch (outcome) {
    BackgroundTaskOutcome.completed =>
      _l10n?.backgroundCompleted ?? 'Generation complete',
    BackgroundTaskOutcome.failed =>
      _l10n?.backgroundFailed ?? 'Generation failed',
    BackgroundTaskOutcome.cancelled =>
      _l10n?.backgroundCancelled ?? 'Generation cancelled',
    BackgroundTaskOutcome.interrupted =>
      _l10n?.backgroundInterrupted ?? 'Background generation interrupted',
  };

  Map<String, Object?> _taskMap(_BackgroundTask task) {
    final detail = switch (task.phase) {
      BackgroundTaskPhase.requesting => _l10n?.backgroundRequesting,
      BackgroundTaskPhase.generating => _l10n?.backgroundGenerating,
      BackgroundTaskPhase.thinking => _l10n?.backgroundThinking,
      BackgroundTaskPhase.tool => _l10n?.backgroundToolRunning,
      BackgroundTaskPhase.retrying => _l10n?.backgroundRetrying,
    };
    return {
      'id': task.id,
      'conversationId': task.conversationId,
      'title': _settings.privacyMode
          ? (_l10n?.backgroundTaskTitle ?? 'Kelivo')
          : task.title,
      'detail': _settings.privacyMode
          ? (_l10n?.backgroundWorking ?? 'Working')
          : '${detail ?? task.phase.name}${task.phase == BackgroundTaskPhase.tool && task.toolName.isNotEmpty ? ': ${task.toolName}' : ''}',
      'tokens': _settings.privacyMode ? 0 : task.tokens,
      if (_settings.continuedProcessingEnabled &&
          task.continuedProgress != null)
        'continuedProgress': task.continuedProgress,
      'startedAt': task.startedAt.millisecondsSinceEpoch,
    };
  }

  Future<void> _sync() {
    _cancelUpdateTimer();
    final snapshot = _snapshot();
    return _enqueue(() => _sendSnapshot(snapshot));
  }

  Map<String, dynamic> _snapshot({Map<String, Object?>? terminal}) => {
    'revision': ++_revision,
    'settings': {
      ..._settings.toJson(),
      'completionSeconds': _settings.completionVisibility.seconds,
      'overlayProgressColor': _overlayProgressColor,
    },
    'tasks': _tasks.values.map(_taskMap).toList(),
    if (_settings.continuedProcessingEnabled && _continuedBatches.isNotEmpty)
      'continuedBatches': _continuedBatches.keys.toList(),
    'terminal': terminal,
    'labels': {
      'app': 'Kelivo',
      'working': _l10n?.backgroundWorking ?? 'Working',
      'tasks': _l10n?.backgroundTasks ?? 'Tasks',
      'stop': _l10n?.backgroundStopTasks ?? 'Stop tasks',
      'open': _l10n?.backgroundOpenChat ?? 'Open chat',
      'close': _l10n?.commonClose ?? 'Close',
      'completed': _l10n?.backgroundCompleted ?? 'Generation complete',
      'stale': _l10n?.backgroundStale ?? 'Open Kelivo to check the task.',
    },
  };

  Future<void> _sendSnapshot(Map<String, dynamic> snapshot) async {
    // Redact queued payloads as well when privacy was enabled while a previous
    // native call was still in flight.
    if (_settings.privacyMode) {
      snapshot['settings'] = {
        ...snapshot['settings'] as Map<String, dynamic>,
        'privacyMode': true,
      };
      void redact(Map<String, Object?> task, {bool terminal = false}) {
        task['title'] = _l10n?.backgroundTaskTitle ?? 'Kelivo';
        if (!terminal) task['detail'] = _l10n?.backgroundWorking ?? 'Working';
        task['tokens'] = 0;
      }

      for (final task in snapshot['tasks'] as List<Map<String, Object?>>) {
        redact(task);
      }
      final terminal = snapshot['terminal'] as Map<String, Object?>?;
      if (terminal != null) redact(terminal, terminal: true);
    }
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'sync',
      snapshot,
    );
    if (result != null) {
      status = MobileBackgroundStatus(result);
      notifyListeners();
    }
  }

  Future<void> refreshStatus() => _enqueue(() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('getStatus');
    if (result != null) status = MobileBackgroundStatus(result);
    notifyListeners();
  });

  /// Called only by explicit settings actions. Neither sync nor status requests
  /// permissions, including when the app is reopened with enabled settings.
  Future<void> requestPermission(String permission) =>
      _settingsAction('requestPermission', permission);

  Future<void> openSettings(String destination) =>
      _settingsAction('openSettings', destination);

  Future<void> _settingsAction(String method, String argument) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>(method, argument);
    } catch (error) {
      _recordError(error);
    }
  }

  /// Await before a real audio source takes ownership; release in all terminal
  /// paths. Native silent audio must never reconfigure an active recording.
  final Set<String> _captureOwners = {};
  bool get hasCaptureAudio => _captureOwners.isNotEmpty;

  Future<void> setAudioOwner(String owner, bool active) async {
    if (platform != TargetPlatform.iOS) return;
    if (owner.startsWith('capture:')) {
      if (active) {
        _captureOwners.add(owner);
        try {
          await pauseSpeech?.call();
        } catch (error) {
          _recordError(error);
        }
      } else {
        _captureOwners.remove(owner);
      }
    }
    await _enqueue(() async {
      await _channel.invokeMethod<void>('audioOwner', {
        'owner': owner,
        'active': active,
      });
    });
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'openConversation') {
      final id = call.arguments as String?;
      if (id != null) NotificationService.openConversation(id);
    } else if (call.method == 'cancelTasks' || call.method == 'interrupted') {
      final args = Map<String, dynamic>.from(call.arguments as Map? ?? {});
      final ids = (args['ids'] as List? ?? []).cast<String>().toSet();
      // A report can replace its batch in Dart before the native card sees
      // the new snapshot. A stop for the batch still owns that report.
      final tasks = _tasks.values
          .where((t) => ids.contains(t.id) || ids.contains(t.continuedFrom))
          .toList();
      if (call.method == 'interrupted') {
        _recordError(args['reason'] ?? 'background_interrupted');
        for (final task in tasks) {
          task.interrupted = true;
        }
      }
      // A channel callback must not wait for cancellation to call back into the
      // same native sync queue (notably while an iOS assertion is expiring).
      for (final id in ids) {
        final cancel = _continuedBatches[id];
        if (cancel != null) unawaited(cancel().catchError(_recordError));
      }
      for (final task in tasks) {
        unawaited(task.cancel().catchError(_recordError));
      }
    } else if (call.method == 'pauseSpeech') {
      final pause = pauseSpeech;
      if (pause != null) unawaited(pause().catchError(_recordError));
    } else if (call.method == 'statusChanged') {
      unawaited(refreshStatus());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      unawaited(_sync());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _foreground = false;
      if (platform == TargetPlatform.iOS &&
          !_settings.backgroundSpeechEnabled) {
        final pause = pauseSpeech;
        if (pause != null) unawaited(pause().catchError(_recordError));
      }
    }
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    if (!supported) return Future<void>.value();
    final previous = _tail;
    final next = previous == null
        ? Future<void>.sync(operation)
        : previous.then((_) => operation());
    late final Future<void> pending;
    pending = next.catchError(_recordError).whenComplete(() {
      if (identical(_tail, pending)) _tail = null;
    });
    return _tail = pending;
  }

  void _recordError(Object error) {
    lastError = error.toString();
    debugPrint('[MobileBackground] $error');
    notifyListeners();
  }

  void _cancelUpdateTimer() {
    _updateTimer?.cancel();
    _updateTimer = null;
  }

  @visibleForTesting
  Future<void> flush() async {
    if (_updateTimer != null) await _sync();
    await _tail;
  }

  @override
  void dispose() {
    _cancelUpdateTimer();
    if (_initialized) {
      WidgetsBinding.instance.removeObserver(this);
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }
}
