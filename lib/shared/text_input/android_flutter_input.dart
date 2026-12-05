import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart' show CodeInputConnection;

import 'android_cursor_anchor.dart';

/// Keeps Flutter's editing buffer and delegates IME requests through the Android
/// host. The paged prompt can additionally route clipboard actions to its owner.
class AndroidFlutterInputConnection
    with TextInputControl
    implements TextInputConnection, CodeInputConnection {
  AndroidFlutterInputConnection(
    this._client,
    TextInputConfiguration config, [
    this._action,
  ]) : _connection = TextInput.attach(_client, config);

  static const channel = MethodChannel('kelivo/flutter_editor_input');
  static int _next = 0;
  static AndroidFlutterInputConnection? _active;
  final int _id = ++_next;
  final TextInputConnection _connection;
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
      _connection.show();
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
    _connection.close();
  }

  @override
  void connectionClosedReceived() {
    _release();
    _connection.connectionClosedReceived();
  }

  @override
  bool get attached => _connection.attached;
  @override
  bool get scribbleInProgress => _connection.scribbleInProgress;
  @override
  void requestAutofill() => _connection.requestAutofill();
  @override
  void updateConfig(TextInputConfiguration configuration) =>
      _connection.updateConfig(configuration);
  @override
  void setEditingState(TextEditingValue value) =>
      _connection.setEditingState(value);
  @override
  void setEditableSizeAndTransform(Size editableBoxSize, Matrix4 transform) =>
      _connection.setEditableSizeAndTransform(editableBoxSize, transform);
  @override
  void setComposingRect(Rect rect) => _connection.setComposingRect(rect);
  @override
  void setCaretRect(Rect rect) => _connection.setCaretRect(rect);
  @override
  void setSelectionRects(List<SelectionRect> selectionRects) =>
      _connection.setSelectionRects(selectionRects);
  @override
  void updateStyle(TextInputStyle style) => _connection.updateStyle(style);
}

class AndroidFlutterInputScope extends AutofillGroup {
  const AndroidFlutterInputScope({
    super.key,
    required super.child,
    this.connect = AndroidFlutterInputConnection.new,
  }) : super(onDisposeAction: AutofillContextAction.cancel);
  final TextInputConnection Function(TextInputClient, TextInputConfiguration)
  connect;
  @override
  AutofillGroupState createState() => _AndroidFlutterInputScopeState();
}

class _AndroidFlutterInputScopeState extends AutofillGroupState {
  @override
  TextInputConnection attach(
    TextInputClient trigger,
    TextInputConfiguration configuration,
  ) => (widget as AndroidFlutterInputScope).connect(trigger, configuration);
}
