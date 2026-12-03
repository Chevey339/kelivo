import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../core/database/business_preferences.dart';
import '../../core/database/business_repository.dart';
import '../../core/database/chat_database_repository.dart';
import '../../core/models/backup.dart';
import '../../core/providers/backup_reminder_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/backup/data_sync.dart';
import '../../core/services/chat/chat_service.dart';
import '../backup/backup_task_runner.dart';
import '../backup/widgets/backup_encryption_tile.dart';
import '../home/controllers/chat_actions.dart';

/// A non-null request always means a blank conversation, even when using
/// the current assistant.
class SafeChatStart {
  const SafeChatStart([this.assistantId]) : _opened = null;
  const SafeChatStart._tracked(this.assistantId, this._opened);

  final String? assistantId;
  final Completer<void>? _opened;

  void trackInitialization(Future<void> initialization) {
    final opened = _opened;
    if (opened != null && !opened.isCompleted) opened.complete(initialization);
  }
}

class SafeLaunchShortcut {
  static const _channel = OptionalMethodChannel('app.safe_launch');
  static bool _pending = false;
  static VoidCallback? _listener;
  static VoidCallback? _onBack;

  static Future<void> install() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'back') {
        _onBack?.call();
      } else if (call.method == 'show') {
        final listener = _listener;
        if (listener == null) {
          _pending = true;
        } else {
          listener();
        }
      }
    });
    if (await _channel.invokeMethod<bool>('takeInitial') == true) {
      _pending = true;
    }
  }

  static Future<void> setAndroidBackHandler(VoidCallback? handler) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final changed = (_onBack == null) != (handler == null);
    _onBack = handler;
    if (changed) {
      await _channel.invokeMethod<void>('setRecoveryBack', handler != null);
    }
  }

  static Future<void> backgroundAndroidTask() =>
      _channel.invokeMethod<void>('background');

  static Future<({String text, List<String> shareIds})>
  takeAndroidDraftInput() async {
    final input = await _channel.invokeMapMethod<String, dynamic>(
      'takeDraftInput',
    );
    return (
      text: input?['text'] as String? ?? '',
      shareIds: (input?['shareIds'] as List?)?.cast<String>() ?? const [],
    );
  }

  static bool takePending() {
    final pending = _pending;
    _pending = false;
    return pending;
  }

  static void listen(VoidCallback? listener) {
    _listener = listener;
    if (listener != null && takePending()) listener();
  }
}

/// The first frame needs no database. Only a user action opens the startup
/// gate, and only a new-chat request starts the regular application.
class SafeLaunchStartup {
  final _requested = Completer<void>();
  final _data = Completer<SafeLaunchData>();
  late final Future<void> Function(SafeChatStart) _openChat;
  Future<void>? _opening;
  Future<void> get requested => _requested.future;

  void admit(
    SafeLaunchData data,
    Future<void> Function(SafeChatStart) openChat,
  ) {
    _openChat = openChat;
    _data.complete(data);
  }

  Future<SafeLaunchData> access() {
    if (!_requested.isCompleted) _requested.complete();
    return _data.future;
  }

  Future<void> start(String? assistantId) async {
    await access();
    await (_opening ??= _open(assistantId).whenComplete(() => _opening = null));
  }

  Future<void> _open(String? assistantId) async {
    final initialized = Completer<void>();
    await _openChat(SafeChatStart._tracked(assistantId, initialized));
    await initialized.future;
  }
}

class SafeLaunchData {
  SafeLaunchData(this.chat, this.business, this.preferences);
  final ChatService chat;
  final BusinessRepository business;
  final BusinessPreferences preferences;
  ChatDatabaseRepository get repository => chat.chatRepositoryOrNull!;

  Future<void> deleteConversation(String id) async {
    await ChatActions.cancelActiveGenerationFor(id);
    await chat.deleteConversationForRecovery(id);
  }

  Future<void> export(BuildContext context) async {
    final existing = context.read<SettingsProvider?>();
    final reminder = context.read<BackupReminderProvider?>();
    final settings = await SettingsProvider.forBackupExport(
      preferences,
      current: existing,
    );
    try {
      if (!context.mounted) return;
      final sync = DataSync(
        chatService: chat,
        businessRepository: business,
        businessPreferences: preferences,
      );
      await exportLocalBackup(
        context,
        prepare: (handle) async => sync.prepareBackupFile(
          const WebDavConfig(),
          recovery: true,
          password: await backupPasswordForExport(context, settings: settings),
          onProgress: handle.report,
          cancelToken: handle.cancelToken,
        ),
        onSaved: () async {
          if (reminder != null) {
            await reminder.recordBackupCompleted();
          } else {
            await BackupReminderProvider.persistLastBackup(
              preferences,
              DateTime.now(),
            );
          }
        },
      );
    } finally {
      if (!identical(existing, settings)) settings.dispose();
    }
  }
}
