import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart' show CodeInputConnection;

/// A native Flutter editing session shared by the platform-specific IME adapters.
class FlutterEditorConnection
    with TextInputControl
    implements TextInputConnection, CodeInputConnection {
  FlutterEditorConnection(TextInputClient client, TextInputConfiguration config)
    : connection = TextInput.attach(client, config);

  @protected
  final TextInputConnection connection;

  @override
  void show() => connection.show();
  @override
  void close() => connection.close();
  @override
  void connectionClosedReceived() => connection.connectionClosedReceived();
  @override
  bool get attached => connection.attached;
  @override
  bool get scribbleInProgress => connection.scribbleInProgress;
  @override
  void requestAutofill() => connection.requestAutofill();
  @override
  void updateConfig(TextInputConfiguration configuration) =>
      connection.updateConfig(configuration);
  @override
  void setEditingState(TextEditingValue value) =>
      connection.setEditingState(value);
  @override
  void setEditableSizeAndTransform(Size editableBoxSize, Matrix4 transform) =>
      connection.setEditableSizeAndTransform(editableBoxSize, transform);
  @override
  void setComposingRect(Rect rect) => connection.setComposingRect(rect);
  @override
  void setCaretRect(Rect rect) => connection.setCaretRect(rect);
  @override
  void setSelectionRects(List<SelectionRect> selectionRects) =>
      connection.setSelectionRects(selectionRects);
  @override
  void updateStyle(TextInputStyle style) => connection.updateStyle(style);
}
