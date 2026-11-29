import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart' show CodeInputConnection;

/// The stock Flutter connection still owns the editing buffer, composing range,
/// caret and deltas. Only this field's keyboard is shown through an Android
/// InputConnectionWrapper, so an IME's own clipboard buttons reach the same
/// document commands as Flutter shortcuts and selection menus.
class AndroidPromptInputConnection
    with TextInputControl
    implements TextInputConnection, CodeInputConnection {
  AndroidPromptInputConnection(
    TextInputClient client,
    TextInputConfiguration config,
    this._action,
  ) : _connection = TextInput.attach(client, config);

  static const channel = MethodChannel('kelivo/prompt_input');
  static int _next = 0;
  static AndroidPromptInputConnection? _active;
  final int _id = ++_next;
  final TextInputConnection _connection;
  final Future<void> Function(String) _action;

  static Future<void> _handle(MethodCall call) async {
    final args = call.arguments as Map;
    final active = _active;
    if (call.method == 'action' &&
        active != null &&
        active.attached &&
        args['session'] == active._id) {
      await active._action(args['action'] as String);
    }
  }

  @override
  void show() {
    _active = this;
    channel.setMethodCallHandler(_handle);
    unawaited(_show());
  }

  Future<void> _show() async {
    // An engine can briefly outlive its Activity during reattachment.
    bool? shown;
    try {
      shown = await channel.invokeMethod<bool>('show', _id);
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

class AndroidPromptInputScope extends AutofillGroup {
  const AndroidPromptInputScope({
    super.key,
    required super.child,
    required this.connect,
  }) : super(onDisposeAction: AutofillContextAction.cancel);
  final TextInputConnection Function(TextInputClient, TextInputConfiguration)
  connect;
  @override
  AutofillGroupState createState() => _AndroidPromptInputScopeState();
}

class _AndroidPromptInputScopeState extends AutofillGroupState {
  @override
  TextInputConnection attach(
    TextInputClient trigger,
    TextInputConfiguration configuration,
  ) => (widget as AndroidPromptInputScope).connect(trigger, configuration);
}
