part of 're_editor.dart';

/// Input transport independent of the renderer and its layout lifecycle.
typedef CodeInputConnectionFactory = CodeInputConnection Function(
    DeltaTextInputClient client, TextInputConfiguration configuration);

/// Owner callbacks retained only until accepted native work has drained.
/// The callbacks must not depend on the lifetime of the renderer or its line
/// controller. The document owner outlives the native close barrier.
class CodeDocumentCallbacks {
  const CodeDocumentCallbacks({this.onSubmitted, this.onContentInserted});
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<KeyboardInsertedContent>? onContentInserted;
}

abstract class CodeDocumentInputClient {
  CodeDocumentCallbacks captureDocumentCallbacks();
}

/// Resolves visual movement without mutating either document or selection.
abstract class CodeNavigationInputClient {
  CodeNavigationLayout? captureNavigationLayout();
  TextSelection resolveVerticalNavigation(
      TextSelection selection, bool up, bool extend);
}

/// A painted insertion point or composing range in editor-local coordinates.
/// Reading a line editor only visits its displayed paragraphs.
class EditorInputGeometry {
  const EditorInputGeometry(this.editor, this.rect);
  final RenderBox editor;
  final Rect rect;

  /// Reveal the insertion line if initial focus precedes its first layout.
  static void revealInsertionPoint(TextInputClient client) {
    if (client is _CodeInputController) {
      client._controller.makePositionVisible(client.selection.start);
    } else if (client is EditableTextState && client.mounted) {
      final selection = client.currentTextEditingValue.selection;
      if (selection.isValid && client.renderEditable.hasSize) {
        client.bringIntoView(TextPosition(offset: selection.start));
      }
    }
  }

  static EditorInputGeometry? fromClient(TextInputClient client,
      {bool composing = false, TextSelection? selection}) {
    if (client is EditableTextState) {
      if (!client.mounted) return null;
      final render = client.renderEditable;
      final value = client.currentTextEditingValue;
      // On focus the controller can already contain the requested selection
      // while the previous frame still paints the old (or invalid) selection.
      final insertion = selection ?? render.selection;
      if (!render.attached ||
          !render.hasSize ||
          insertion == null ||
          !insertion.isValid) {
        return null;
      }
      final range = value.composing;
      final marked = composing && range.isValid && !range.isCollapsed
          ? render.getRectForComposingRange(range)
          : null;
      return EditorInputGeometry(
          render,
          marked ??
              render.getLocalRectForCaret(
                insertion.isCollapsed
                    ? insertion.extent
                    : TextPosition(offset: insertion.start),
              ));
    }
    if (client is! _CodeInputController) return null;
    final render = client._editorKey?.currentContext?.findRenderObject();
    if (render is! _CodeFieldRender || !render.attached || !render.hasSize) {
      return null;
    }
    final range = client.composing;
    if (composing && range.isValid && !range.isCollapsed) {
      final line = client.selection.extent;
      final start = render.calculateTextPositionViewportOffset(
          line.copyWith(offset: range.start));
      final end = render.calculateTextPositionViewportOffset(
          line.copyWith(offset: range.end));
      if (start != null && end != null) {
        return EditorInputGeometry(
            render, Rect.fromPoints(start, end + Offset(0, render.lineHeight)));
      }
    }
    final offset =
        render.calculateTextPositionViewportOffset(client.selection.start);
    if (offset == null) return null;
    return EditorInputGeometry(
        render, offset & Size(render.cursorWidth, render.lineHeight));
  }
}

/// Lets stock TextFields and the line editor decorate the same Flutter
/// connection. This leaves the line editor's incremental editing protocol intact.
class EditorInputConnectionScope extends AutofillGroup {
  const EditorInputConnectionScope(
      {super.key, required super.child, required this.connect})
      : super(onDisposeAction: AutofillContextAction.cancel);
  final TextInputConnection Function(TextInputClient, TextInputConfiguration)
      connect;

  @override
  AutofillGroupState createState() => _EditorInputScopeState();
}

class _EditorInputScopeState extends AutofillGroupState {
  @override
  TextInputConnection attach(
          TextInputClient client, TextInputConfiguration configuration) =>
      (widget as EditorInputConnectionScope).connect(client, configuration);
}

abstract class CodeInputConnection {
  bool get attached;
  void setEditingState(TextEditingValue value);
  void updateConfig(TextInputConfiguration configuration);
  void setComposingRect(Rect rect);
  void setCaretRect(Rect rect);
  void setEditableSizeAndTransform(Size size, Matrix4 transform);
  void show();
  void close();
}

class _FlutterCodeInputConnection implements CodeInputConnection {
  _FlutterCodeInputConnection(
      DeltaTextInputClient client, TextInputConfiguration configuration)
      : connection = _attach(client, configuration);

  static TextInputConnection _attach(
      DeltaTextInputClient client, TextInputConfiguration configuration) {
    final context = client is _CodeInputController
        ? client._editorKey?.currentContext
        : null;
    final scope = context == null ? null : AutofillGroup.maybeOf(context);
    return scope is _EditorInputScopeState
        ? scope.attach(client, configuration)
        : TextInput.attach(client, configuration);
  }

  final TextInputConnection connection;
  @override
  bool get attached => connection.attached;
  @override
  void setEditingState(TextEditingValue value) =>
      connection.setEditingState(value);
  @override
  void updateConfig(TextInputConfiguration configuration) =>
      connection.updateConfig(configuration);
  @override
  void setComposingRect(Rect rect) => connection.setComposingRect(rect);
  @override
  void setCaretRect(Rect rect) => connection.setCaretRect(rect);
  @override
  void setEditableSizeAndTransform(Size size, Matrix4 transform) =>
      connection.setEditableSizeAndTransform(size, transform);
  @override
  void show() => connection.show();
  @override
  void close() => connection.close();
}
