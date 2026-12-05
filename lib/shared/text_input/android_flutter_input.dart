import 'dart:async';

import 'package:flutter/services.dart';

import 'android_cursor_anchor.dart';
import 'flutter_editor_connection.dart';

/// Keeps Flutter's editing buffer and delegates IME requests through the Android
/// host. The paged prompt can additionally route clipboard actions to its owner.
class AndroidFlutterInputConnection extends FlutterEditorConnection {
  AndroidFlutterInputConnection(
    this._client,
    TextInputConfiguration config, [
    this._action,
  ]) : super(_client, config);

  static const channel = MethodChannel('kelivo/flutter_editor_input');
  static int _next = 0;
  static AndroidFlutterInputConnection? _active;
  final int _id = ++_next;
  final TextInputClient _client;
  final Future<void> Function(String)? _action;

  static Future<void> _handle(MethodCall call) async {
    final args = call.arguments as Map;
    final active = _active;
    if (call.method == 'action' &&
        active != null &&
        active.attached &&
        args['session'] == active._id) {
      await active._action?.call(args['action'] as String);
    }
  }

  @override
  void show() {
    _active = this;
    AndroidCursorAnchor.attach(_id, _client);
    channel.setMethodCallHandler(_handle);
    unawaited(_show());
  }

  Future<void> _show() async {
    // An engine can briefly outlive its Activity during reattachment.
    bool? shown;
    try {
      shown = await channel.invokeMethod<bool>('show', {
        'session': _id,
        'clipboard': _action != null,
      });
    } on MissingPluginException {
      shown = false;
    }
    if (shown != true && attached && identical(_active, this)) {
      connection.show();
    }
  }

  void _release() {
    if (!identical(_active, this)) return;
    _active = null;
    AndroidCursorAnchor.detach(_id);
    unawaited(_closeNative());
  }

  Future<void> _closeNative() async {
    try {
      await channel.invokeMethod<void>('close', _id);
    } on MissingPluginException {
      // The Activity already removed its input host.
    }
  }

  @override
  void close() {
    _release();
    connection.close();
  }

  @override
  void connectionClosedReceived() {
    _release();
    connection.connectionClosedReceived();
  }
}
