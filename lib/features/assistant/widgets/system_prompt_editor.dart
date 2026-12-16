import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart' show EditorInputConnectionScope;

import '../../../l10n/app_localizations.dart';

import '../../../icons/lucide_adapter.dart';
import '../../../shared/widgets/ios_tactile.dart';
import '../../../shared/widgets/app_text_selection_toolbar.dart';
import '../../../shared/widgets/long_message_editor.dart';
import '../../../utils/utf16_safe_cut.dart';
import '../../../shared/text_input/android_flutter_input.dart';

typedef _Page = ({String source, int start, int end});
typedef _PromptVersion = ({
  List<_Page> pages,
  int page,
  TextSelection selection,
  String lineEnding,
});

/// Re-Editor virtualizes lines, but a minified file can be one huge line and
/// bidi or accessibility input needs Flutter's paragraph editor. Give either
/// renderer a bounded window while keeping the original prompt verbatim.
class SystemPromptDraft extends ChangeNotifier {
  SystemPromptDraft(String text) {
    _load(text, atEnd: false);
    _history = ValueNotifier(_version());
    field.addListener(_fieldChanged);
  }

  static const _pageSize = 8192;
  final field = TextEditingController();
  final _pages = <_Page>[];
  Future<String>? _snapshot;
  late final ValueNotifier<_PromptVersion> _history;
  String? _selectedPage;
  bool _compositionPending = false;
  bool _disposed = false;
  int _edit = 0;
  int _interaction = 0;
  bool _applyingClipboard = false;
  Future<void> _clipboardTail = Future.value();

  void _interacted() {
    if (!_applyingClipboard) _interaction++;
  }

  void _applyClipboard(VoidCallback update) {
    _applyingClipboard = true;
    try {
      update();
    } finally {
      _applyingClipboard = false;
    }
  }

  String _lineEnding = '\n';
  int _page = 0;
  int get pageCount => _pages.length;

  // Keep an immutable snapshot for an in-flight save. An edit can start a new
  // snapshot while a worker joins the previous one.
  Future<String> snapshot() => _snapshot ??= _pages.length < 8
      ? SynchronousFuture(_join(_pages))
      : compute(_join, List<_Page>.of(_pages));

  static String _join(List<_Page> pages) =>
      pages.map((p) => p.source.substring(p.start, p.end)).join();

  void replace(String text, {bool atEnd = false}) {
    _load(text, atEnd: atEnd);
    _history.value = _version();
  }

  _PromptVersion _version() => (
    pages: List<_Page>.of(_pages),
    page: _page,
    selection: field.selection,
    lineEnding: _lineEnding,
  );

  void _restore(_PromptVersion version) {
    _pages
      ..clear()
      ..addAll(version.pages);
    _snapshot = null;
    _show(
      version.page,
      0,
      selection: version.selection,
      lineEnding: version.lineEnding,
    );
    _history.value = version;
  }

  void _load(String text, {required bool atEnd}) {
    _snapshot = SynchronousFuture(text);
    _pages
      ..clear()
      ..addAll(_split(text));
    final page = atEnd ? _pages.length - 1 : 0;
    _show(page, atEnd ? _pages[page].end - _pages[page].start : -1);
  }

  static Iterable<_Page> _split(String source) sync* {
    var start = 0;
    // Leave a little room for typing at the end of a full page.
    while (source.length - start > _pageSize * 2) {
      var end = utf16SafeHeadEnd(source, start + _pageSize);
      if (source.codeUnitAt(end - 1) == 13 && source.codeUnitAt(end) == 10) {
        end--;
      }
      yield (source: source, start: start, end: end);
      start = end;
    }
    yield (source: source, start: start, end: source.length);
  }

  void _show(
    int page,
    int caret, {
    TextSelection? selection,
    String? lineEnding,
  }) {
    _interacted();
    _selectedPage = null;
    _compositionPending = false;
    _page = page;
    final p = _pages[page];
    final raw = p.source.substring(p.start, p.end);
    // Use LF in the line editor for uniform Windows or classic Mac text.
    // Preserve mixed endings verbatim in the bounded paragraph editor.
    final first = RegExp(r'\r\n?|\n').firstMatch(raw)?.group(0);
    _lineEnding =
        lineEnding ??
        (first != null &&
                first != '\n' &&
                !raw.replaceAll(first, '').contains(RegExp(r'[\r\n]'))
            ? first
            : '\n');
    String display(String value) =>
        _lineEnding == '\n' ? value : value.replaceAll(_lineEnding, '\n');
    final shown = display(raw);
    field.value = TextEditingValue(
      text: shown,
      selection:
          selection ??
          TextSelection.collapsed(
            offset: caret <= 0
                ? caret
                : caret == raw.length
                ? shown.length
                : display(raw.substring(0, caret)).length,
          ),
    );
    notifyListeners();
  }

  void _goTo(int page) {
    final all = _selectedPage != null;
    _show(page, 0);
    if (all) _selectAll();
  }

  void _selectAll() {
    if (_selectedPage == null) _interacted();
    field.selection = TextSelection(
      baseOffset: 0,
      extentOffset: field.text.length,
    );
    _selectedPage = field.text;
  }

  void _fieldChanged() {
    _interacted();
    final value = field.value;
    if (_selectedPage != null &&
        value.text == _selectedPage &&
        (value.selection.start != 0 ||
            value.selection.end != value.text.length)) {
      _selectedPage = null;
    }
    if (!_compositionPending || !value.composing.isCollapsed) return;
    final edit = _edit;
    // The text and composing updates can be delivered separately. Finish the
    // layout after the input client has finished this notification.
    scheduleMicrotask(() {
      if (!_disposed &&
          _compositionPending &&
          edit == _edit &&
          field.value.composing.isCollapsed) {
        acceptEdit();
      }
    });
  }

  void insert(String text) {
    if (_selectedPage != null) {
      replace(text, atEnd: true);
      return;
    }
    if (!field.selection.isValid) {
      final last = _pages.last;
      _show(_pages.length - 1, last.end - last.start);
    }
    final range = field.selection;
    final next = field.value
        .replaced(range, text)
        .copyWith(
          selection: TextSelection.collapsed(offset: range.start + text.length),
          composing: TextRange.empty,
        );
    if (next.text.length > _pageSize * 2) {
      _applyEdit(next);
    } else {
      field.value = next;
      acceptEdit();
    }
  }

  void acceptEdit() => _applyEdit(field.value);

  void _applyEdit(TextEditingValue value) {
    String stored(String value) => _lineEnding == '\n'
        ? value
        : value.replaceAll(RegExp(r'\r\n|\n'), _lineEnding);
    final edited = stored(value.text);
    _edit++;
    _snapshot = null;
    if (_selectedPage != null) {
      _selectedPage = null;
      _pages
        ..clear()
        ..add((source: edited, start: 0, end: edited.length));
      _page = 0;
      notifyListeners();
    }
    _compositionPending =
        value.composing.isValid && !value.composing.isCollapsed;
    if (_compositionPending) {
      _pages[_page] = (source: edited, start: 0, end: edited.length);
      return;
    }
    if (edited.isEmpty && pageCount > 1) {
      _pages.removeAt(_page);
      if (_page == pageCount) {
        final last = _pages.last;
        _show(pageCount - 1, last.end - last.start);
      } else {
        _goTo(_page);
      }
    } else if (edited.length <= _pageSize * 2) {
      _pages[_page] = (source: edited, start: 0, end: edited.length);
    } else {
      final pages = _split(edited).toList();
      final caret = value.selection.isValid
          ? stored(value.text.substring(0, value.selection.extentOffset)).length
          : edited.length;
      final index = pages.indexWhere((p) => p.end >= caret);
      _pages.replaceRange(_page, _page + 1, pages);
      _show(_page + index, caret - pages[index].start);
    }
    _history.value = _version();
  }

  @override
  void dispose() {
    _disposed = true;
    _history.dispose();
    field.dispose();
    super.dispose();
  }
}

class SystemPromptEditor extends StatefulWidget {
  const SystemPromptEditor({
    super.key,
    required this.draft,
    required this.decoration,
    this.expanded = false,
    this.readOnly = false,
    this.focusNode,
    this.onChanged,
  });

  final SystemPromptDraft draft;
  final InputDecoration decoration;
  final bool expanded;
  final bool readOnly;
  final FocusNode? focusNode;
  final VoidCallback? onChanged;

  @override
  State<SystemPromptEditor> createState() => _SystemPromptEditorState();
}

class _SystemPromptEditorState extends State<SystemPromptEditor> {
  final _ownFocus = FocusNode();
  final _undo = UndoHistoryController();
  SystemPromptDraft get draft => widget.draft;

  late final _androidPrompt = !kIsWeb && Platform.isAndroid;
  AndroidFlutterInputConnection _connectAndroid(
    TextInputClient client,
    TextInputConfiguration config,
  ) => AndroidFlutterInputConnection(client, config, _nativeAction);

  Future<void> _nativeAction(String command) async {
    if (!mounted || widget.readOnly) return;
    switch (command) {
      case 'selectAll':
        draft._selectAll();
      case 'localSelection':
        draft._interacted();
        draft._selectedPage = null;
      case 'copy':
        await _copySelection(cut: false);
      case 'cut':
        await _copySelection(cut: true);
      case 'paste':
        await _paste();
    }
  }

  // Preserve user command order across worker joins and OS clipboard calls.
  // An intervening user edit or change of selection invalidates a queued write.
  Future<void> _clipboard(Future<void> Function(bool Function()) command) {
    final owner = draft;
    final interaction = owner._interaction;
    bool current() =>
        mounted &&
        identical(draft, owner) &&
        interaction == owner._interaction &&
        !widget.readOnly;
    final task = owner._clipboardTail.then((_) async {
      if (current()) await command(current);
    });
    // A platform clipboard failure must not prevent subsequent commands.
    owner._clipboardTail = task.catchError((Object _) {});
    return task;
  }

  Future<void> _paste() => _clipboard((current) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!current() || data?.text == null) return;
    draft._applyClipboard(() => draft.insert(data!.text!));
    widget.onChanged?.call();
  });

  Future<void> _copySelection({required bool cut, bool all = false}) =>
      _clipboard((current) async {
        final before = draft.field.value;
        if (!all &&
            (!before.selection.isValid || before.selection.isCollapsed)) {
          return;
        }
        final text = all || draft._selectedPage != null
            ? await draft.snapshot()
            : before.selection.textInside(before.text);
        if (!mounted) return;
        await Clipboard.setData(ClipboardData(text: text));
        if (cut && current()) {
          draft._applyClipboard(() => draft.insert(''));
          widget.onChanged?.call();
        }
      });

  Widget _menu(
    BuildContext context,
    TextSelectionToolbarAnchors anchors,
    List<ContextMenuButtonItem> items,
    VoidCallback close,
    VoidCallback nativeClose,
  ) {
    return AppTextSelectionToolbar(
      selectionContext: context,
      anchors: anchors,
      onDismiss: nativeClose,
      buttonItems: [
        for (final item in items)
          switch (item.type) {
            ContextMenuButtonType.selectAll => item.copyWith(
              onPressed: () {
                item.onPressed?.call();
                draft._selectAll();
              },
            ),
            ContextMenuButtonType.paste => item.copyWith(
              onPressed: () {
                unawaited(_paste());
                close();
              },
            ),
            ContextMenuButtonType.copy ||
            ContextMenuButtonType.cut => item.copyWith(
              onPressed: () {
                unawaited(
                  _copySelection(cut: item.type == ContextMenuButtonType.cut),
                );
                close();
              },
            ),
            _ => item,
          },
      ],
    );
  }

  @override
  void dispose() {
    _ownFocus.dispose();
    _undo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UndoHistory<_PromptVersion>(
    value: draft._history,
    focusNode: widget.focusNode ?? _ownFocus,
    controller: _undo,
    onTriggered: (version) {
      draft._restore(version);
      widget.onChanged?.call();
    },
    child: ListenableBuilder(
      listenable: draft,
      builder: (context, _) {
        final editor = LongMessageEditor(
          key: ObjectKey(draft),
          controller: draft.field,
          textCapitalization: TextCapitalization.sentences,
          inputConnectionFactory: _androidPrompt ? _connectAndroid : null,
          focusNode: widget.focusNode ?? _ownFocus,
          documentUndoController: _undo,
          documentClipboardActions: draft.pageCount > 1,
          contextMenuBuilder: draft.pageCount > 1 ? _menu : null,
          autofocus: widget.expanded,
          expands: widget.expanded,
          readOnly: widget.readOnly,
          minLines: null,
          maxLines: widget.expanded ? null : 8,
          decoration: widget.decoration,
          onChanged: (_) {
            draft.acceptEdit();
            widget.onChanged?.call();
          },
        );

        final input = _androidPrompt
            ? EditorInputConnectionScope(
                connect: _connectAndroid,
                child: editor,
              )
            : editor;
        final material = MaterialLocalizations.of(context);
        String pageLabel(int page) =>
            '${material.formatDecimal(page + 1)} / ${material.formatDecimal(draft.pageCount)}';
        return Actions(
          actions: {
            if (draft.pageCount > 1) ...{
              PasteTextIntent: CallbackAction<PasteTextIntent>(
                onInvoke: (_) => _paste(),
              ),
              SelectAllTextIntent: CallbackAction<SelectAllTextIntent>(
                onInvoke: (_) => draft._selectAll(),
              ),
              CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
                onInvoke: (intent) =>
                    _copySelection(cut: intent.collapseSelection),
              ),
            },
          },
          child: Column(
            mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (widget.expanded) Expanded(child: input) else input,
              if (draft.pageCount > 1)
                Row(
                  children: [
                    IosIconButton(
                      icon: Lucide.ChevronLeft,
                      tooltip: material.previousPageTooltip,
                      enabled: draft._page > 0,
                      onTap: () => draft._goTo(draft._page - 1),
                    ),
                    Expanded(
                      child: Slider(
                        min: 0,
                        max: (draft.pageCount - 1).toDouble(),
                        value: draft._page.toDouble(),
                        divisions: draft.pageCount - 1,
                        onChanged: (v) {
                          if (v.round() != draft._page) draft._goTo(v.round());
                        },
                        semanticFormatterCallback: (v) => pageLabel(v.round()),
                      ),
                    ),
                    Text(pageLabel(draft._page)),
                    IosIconButton(
                      icon: Lucide.ChevronRight,
                      tooltip: material.nextPageTooltip,
                      enabled: draft._page + 1 < draft.pageCount,
                      onTap: () => draft._goTo(draft._page + 1),
                    ),
                    if (widget.expanded) ...[
                      IosIconButton(
                        icon: Lucide.Copy,
                        tooltip: AppLocalizations.of(
                          context,
                        )!.selectCopyPageCopyAll,
                        onTap: () => _copySelection(cut: false, all: true),
                      ),
                      IosIconButton(
                        icon: Lucide.Trash2,
                        tooltip: AppLocalizations.of(
                          context,
                        )!.assistantEditClearButton,
                        onTap: () {
                          draft.replace('');
                          widget.onChanged?.call();
                        },
                      ),
                    ],
                  ],
                ),
            ],
          ),
        );
      },
    ),
  );
}
