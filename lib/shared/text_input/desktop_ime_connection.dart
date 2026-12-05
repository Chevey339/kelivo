import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

import 'flutter_editor_connection.dart';

/// The Windows and GTK embedders use the marked-text rectangle to position
/// the IME, including the very first candidate before there is marked text.
class DesktopImeConnection extends FlutterEditorConnection {
  DesktopImeConnection(this._client, TextInputConfiguration configuration)
    : super(_client, configuration) {
    if (_linux) {
      _linuxOwner = this;
      _sendLinux(null, force: true);
    }
  }

  static const _channel = OptionalMethodChannel('kelivo/linux_ime_cursor');
  static DesktopImeConnection? _linuxOwner;
  final TextInputClient _client;
  final bool _linux = defaultTargetPlatform == TargetPlatform.linux;
  Rect? _lastLinuxRect;
  bool _watching = false;
  bool _pendingShow = false;
  bool _showScheduled = false;

  static Widget wrap(Widget child) {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.windows &&
            defaultTargetPlatform != TargetPlatform.linux)) {
      return child;
    }
    return EditorInputConnectionScope(
      connect: DesktopImeConnection.new,
      child: child,
    );
  }

  @override
  void show() {
    if (_showScheduled) return;
    _showScheduled = true;
    // EditableText finishes select-all-on-focus after asking the connection
    // to show. Resolve that selection before activating the native IME.
    scheduleMicrotask(() {
      _showScheduled = false;
      if (!attached) return;
      _pendingShow = true;
      _updateGeometry();
      // EditableText supplies geometry after every frame. The line editor
      // also needs a new sample when scrolling or an ancestor moves.
      if ((_pendingShow || _client is! EditableTextState) && !_watching) {
        _watching = true;
        SchedulerBinding.instance.addPostFrameCallback(_afterLayout);
        SchedulerBinding.instance.ensureVisualUpdate();
      }
    });
  }

  void _afterLayout(Duration _) {
    if (!attached) return;
    _updateGeometry();
    if (_pendingShow) {
      // Restored long drafts can require another layout to paint the caret.
      EditorInputGeometry.revealInsertionPoint(_client);
    }
    if (_pendingShow || _client is! EditableTextState) {
      SchedulerBinding.instance.addPostFrameCallback(_afterLayout);
    } else {
      _watching = false;
    }
  }

  @override
  void setComposingRect(Rect rect) {
    // EditableText falls back to text offset zero when no composition exists.
    // Resolve the insertion point from this client's painted selection instead.
    _updateGeometry();
  }

  void _updateGeometry() {
    if (!attached) return;
    final client = _client;
    // IMM excludes the marked text, while GTK asks for the insertion caret.
    final geometry = EditorInputGeometry.fromClient(
      client,
      composing: !_linux,
      selection: client is EditableTextState
          ? client.currentTextEditingValue.selection
          : null,
    );
    if (geometry == null ||
        !(Offset.zero & geometry.editor.size)
            .inflate(1)
            .overlaps(geometry.rect)) {
      if (_linux) _sendLinux(null);
      return;
    }
    final transform = geometry.editor.getTransformTo(null);
    connection.setEditableSizeAndTransform(geometry.editor.size, transform);
    connection.setComposingRect(geometry.rect);
    if (_linux) {
      final rect = MatrixUtils.transformRect(transform, geometry.rect);
      _sendLinux(rect.isFinite && rect.height > 0 ? rect : null);
    }
    if (_pendingShow) {
      _pendingShow = false;
      super.show();
    }
  }

  void _sendLinux(Rect? rect, {bool force = false}) {
    if (!identical(_linuxOwner, this) || (!force && rect == _lastLinuxRect)) {
      return;
    }
    _lastLinuxRect = rect;
    unawaited(
      _channel.invokeMethod<void>(
        'setCursorRect',
        rect == null
            ? null
            : Float64List.fromList([
                rect.left,
                rect.top,
                rect.right,
                rect.bottom,
              ]),
      ),
    );
  }

  void _release() {
    if (identical(_linuxOwner, this)) {
      _sendLinux(null);
      _linuxOwner = null;
    }
  }

  @override
  void close() {
    _release();
    super.close();
  }

  @override
  void connectionClosedReceived() {
    _release();
    super.connectionClosedReceived();
  }
}
