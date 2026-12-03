import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../core/database/business_preferences.dart';
import '../../core/database/business_repository.dart';
import '../../core/database/chat_database_repository.dart';
import '../../core/models/backup.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/services/backup/data_sync.dart';
import '../../core/services/chat/chat_service.dart';
import '../backup/backup_task_runner.dart';
import '../backup/widgets/backup_encryption_tile.dart';
import '../home/controllers/chat_actions.dart';

/// A non-null request always means a blank conversation, even when using
/// the current assistant.
class SafeChatStart {
  const SafeChatStart([this.assistantId]);
  final String? assistantId;
}

class IosSafeLaunchShortcut {
  static const _channel = MethodChannel('app.safe_launch');
  static bool _pending = false;
  static VoidCallback? _listener;

  static Future<void> install() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'show') {
        final listener = _listener;
        if (listener == null) {
          _pending = true;
        } else {
          listener();
        }
      }
    });
    try {
      if (await _channel.invokeMethod<bool>('takeInitial') == true) {
        _pending = true;
      }
    } on MissingPluginException {
      // A Flutter engine without the application delegate can still start normally.
    }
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
  final ready = Completer<SafeLaunchData>();
  final enter = Completer<SafeChatStart>();
  final opened = Completer<void>();
  Future<void> get requested => _requested.future;

  Future<SafeLaunchData> access() {
    if (!_requested.isCompleted) _requested.complete();
    return ready.future;
  }

  Future<void> start(String? assistantId) async {
    await access();
    if (!enter.isCompleted) enter.complete(SafeChatStart(assistantId));
    await opened.future;
  }
}

class SafeLaunchData {
  SafeLaunchData(this.chat, this.business, this.preferences);
  final ChatService chat;
  final BusinessRepository business;
  final BusinessPreferences preferences;
  ChatDatabaseRepository get repository => chat.chatRepositoryOrNull!;

  Future<void> deleteConversation(String id) async {
    if (chat.initialized) {
      await ChatActions.cancelActiveGenerationFor(id);
      await chat.deleteConversation(id);
    } else {
      await repository.deleteConversation(id);
    }
  }

  Future<void> export(BuildContext context) async {
    final existing = context.read<SettingsProvider?>();
    final settings =
        existing ?? await SettingsProvider.forBackupExport(preferences);
    try {
      await settings.loaded;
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
          password: await backupPasswordForExport(context, settings: settings),
          onProgress: handle.report,
          cancelToken: handle.cancelToken,
        ),
      );
    } finally {
      if (existing == null) settings.dispose();
    }
  }
}
