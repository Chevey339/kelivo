import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart' show CodeInputCaret;

/// Reads the painted caret after layout, only while the Android IME requests
/// it. Scrolling and ancestor transforms can move it without a text edit.
class AndroidCursorAnchor {
  AndroidCursorAnchor._(this.session, this.client, this.editingValue);

  static const _channel = MethodChannel('kelivo/cursor_anchor');
  static AndroidCursorAnchor? _active;
  final Object session;
  final TextInputClient client;
  final TextEditingValue? Function() editingValue;
  int? _request;

  static void attach(
    Object session,
    TextInputClient client, {
    TextEditingValue? Function()? editingValue,
  }) {
    if (_active?.session == session && identical(_active?.client, client)) {
      return;
    }
    _active = AndroidCursorAnchor._(
      session,
      client,
      editingValue ?? () => client.currentTextEditingValue,
    );
    _channel.setMethodCallHandler(_handle);
  }

  static void detach(Object session) {
    if (_active?.session == session) _active = null;
  }

  static Future<void> _handle(MethodCall call) async {
    final active = _active;
    final args = call.arguments as Map;
    if (call.method != 'request' ||
        active == null ||
        active.session != args['session']) {
      return;
    }
    active._watch(args['request'] as int, args['mode'] as int);
  }

  void _watch(int request, int mode) {
    _request = request;
    if (mode == 0) return;
    final scheduler = SchedulerBinding.instance;
    ({Rect rect, int flags})? lastMarker;
    TextEditingValue? lastValue;
    var hasAccepted = false;
    var retried = false;
    Future<void> afterLayout(Duration _) async {
      if (!identical(this, _active) || request != _request) return;
      final marker = _marker();
      final value = editingValue();
      var catchUp = false;
      if (!hasAccepted || marker != lastMarker || value != lastValue) {
        final accepted = await _channel.invokeMethod<bool>('update', {
          'request': request,
          'selection': value == null
              ? null
              : [value.selection.baseOffset, value.selection.extentOffset],
          'marker': marker == null
              ? null
              : [
                  marker.rect.left,
                  marker.rect.top,
                  marker.rect.bottom,
                  marker.flags,
                ],
        });
        if (!identical(this, _active) || request != _request) return;
        if (accepted == true) {
          if ((mode & 2) == 0) return;
          lastMarker = marker;
          lastValue = value;
          hasAccepted = true;
        } else {
          // The native and painted selections can catch up in either order.
          // A rejected snapshot is eligible again even if its geometry is identical.
          hasAccepted = false;
        }
        // Catch changes during the round trip. A persistently unapplied edit
        // waits for normal frames instead of forcing the engine to render at idle.
        catchUp = accepted == true || !retried;
        retried = accepted != true;
      }
      scheduler.addPostFrameCallback(afterLayout);
      if (catchUp) scheduler.ensureVisualUpdate();
    }

    scheduler.addPostFrameCallback(afterLayout);
    scheduler.ensureVisualUpdate();
  }

  ({Rect rect, int flags})? _marker() {
    final input = client;
    final CodeInputCaret? layout;
    if (input is EditableTextState) {
      if (!input.mounted) return null;
      final editor = input.renderEditable;
      final selection = editor.selection;
      if (!editor.attached ||
          !editor.hasSize ||
          selection == null ||
          !selection.isValid) {
        return null;
      }
      layout = CodeInputCaret(
        editor,
        editor.getLocalRectForCaret(
          selection.isCollapsed
              ? selection.extent
              : TextPosition(offset: selection.start),
        ),
      );
    } else {
      layout = CodeInputCaret.fromClient(input);
    }
    if (layout == null) return null;
    final bounds = Offset.zero & layout.editor.size;
    final caret = layout.rect;
    final rect = MatrixUtils.transformRect(
      layout.editor.getTransformTo(null),
      caret,
    );
    if (!rect.isFinite || rect.height <= 0) return null;
    // Android CursorAnchorInfo.FLAG_HAS_VISIBLE_REGION / HAS_INVISIBLE_REGION.
    final visible = bounds.overlaps(caret);
    final clipped =
        !bounds.contains(caret.topLeft) ||
        caret.bottom > bounds.bottom ||
        caret.right > bounds.right;
    return (rect: rect, flags: (visible ? 1 : 0) | (clipped ? 2 : 0));
  }
}
