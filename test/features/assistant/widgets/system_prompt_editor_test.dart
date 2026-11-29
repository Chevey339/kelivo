import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

import 'package:Kelivo/features/assistant/widgets/system_prompt_editor.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

void main() {
  test(
    'inserting a variable before focusing appends it to the full prompt',
    () async {
      final source = 'rule\r\n' * 5000;
      final draft = SystemPromptDraft(source);
      addTearDown(draft.dispose);
      draft.insert('{cur_date}');
      expect(await draft.snapshot() == '$source{cur_date}', isTrue);
      draft.field.clear();
      draft.acceptEdit();
      final previous = await draft.snapshot();
      draft.insert('replacement');
      expect(await draft.snapshot() == '${previous}replacement', isTrue);
    },
  );

  testWidgets('a multi-megabyte unbroken line is editable at both ends', (
    tester,
  ) async {
    final source = "${'a' * 8191}🙂${'x' * (4 << 20)}END";
    final draft = SystemPromptDraft(source);
    addTearDown(draft.dispose);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SystemPromptEditor(
            draft: draft,
            decoration: const InputDecoration(),
            expanded: true,
          ),
        ),
      ),
    );
    final finder = find.byType(CodeEditor);
    CodeLineEditingController editor() =>
        tester.widget<CodeEditor>(finder).controller!;
    expect(editor().text, 'a' * 8191);
    await tester.tap(find.byTooltip('Next page'));
    await tester.pump();
    expect(editor().text, startsWith('🙂'));
    editor().selection = const CodeLineSelection.collapsed(index: 0, offset: 2);
    editor().replaceSelection('中');
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(slider.max);
    await tester.pump();
    expect(editor().text.length, lessThanOrEqualTo(16384));
    expect(editor().text, endsWith('END'));
    // A manually dragged selection stays local to the visible page.
    editor().selection = CodeLineSelection(
      baseIndex: 0,
      baseOffset: 0,
      extentIndex: 0,
      extentOffset: editor().text.length,
    );
    editor().replaceSelection('last page');
    final saved = await tester.runAsync(draft.snapshot);
    expect(saved!.length, lessThan(source.length));
    expect(saved.startsWith("${'a' * 8191}🙂中"), isTrue);
    expect(saved.endsWith('last page'), isTrue);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.tap(find.byTooltip('Copy All'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(copied == saved, isTrue);
    expect(tester.takeException(), isNull);
  });

  Future<void> show(
    WidgetTester tester,
    SystemPromptDraft draft,
    FocusNode focus,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SystemPromptEditor(
            draft: draft,
            focusNode: focus,
            decoration: const InputDecoration(),
            expanded: true,
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> chord(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    bool shift = false,
  }) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(key);
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
  }

  CodeLineEditingController lines(WidgetTester tester) =>
      tester.widget<CodeEditor>(find.byType(CodeEditor)).controller!;

  testWidgets(
    'Ctrl+A replaces or cuts the entire document, and page navigation preserves undo',
    (tester) async {
      final original = 'first${'a' * 24000}last';
      final draft = SystemPromptDraft(original);
      final focus = FocusNode();
      addTearDown(draft.dispose);
      addTearDown(focus.dispose);
      await show(tester, draft, focus);
      final first = lines(tester);
      first.selection = const CodeLineSelection.collapsed(index: 0, offset: 0);
      first.replaceSelection('edited:');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byTooltip('Next page'));
      focus.requestFocus();
      await tester.pump();
      await chord(tester, LogicalKeyboardKey.keyZ);
      expect(await draft.snapshot() == original, isTrue);
      await chord(tester, LogicalKeyboardKey.keyZ, shift: true);
      expect(await draft.snapshot() == 'edited:$original', isTrue);

      await chord(tester, LogicalKeyboardKey.keyA);
      lines(tester).replaceSelection('new prompt');
      await tester.pump(const Duration(milliseconds: 600));
      expect(await draft.snapshot(), 'new prompt');
      await chord(tester, LogicalKeyboardKey.keyZ);
      expect(await draft.snapshot() == 'edited:$original', isTrue);

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await chord(tester, LogicalKeyboardKey.keyA);
      await chord(tester, LogicalKeyboardKey.keyX);
      expect(copied == 'edited:$original', isTrue);
      expect(await draft.snapshot(), '');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'a delayed page Cut cannot clear a later document selection, and pasting identical visible text replaces all pages',
    (tester) async {
      final source = 'window' * 4000;
      final draft = SystemPromptDraft(source);
      final focus = FocusNode();
      addTearDown(draft.dispose);
      addTearDown(focus.dispose);
      await show(tester, draft, focus);
      final window = draft.field.text;
      final put = Completer<void>();
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String;
            await put.future;
          }
          if (call.method == 'Clipboard.getData') return {'text': clipboard};
          return null;
        },
      );
      lines(tester).selection = CodeLineSelection(
        baseIndex: 0,
        baseOffset: 0,
        extentIndex: 0,
        extentOffset: window.length,
      );
      await chord(tester, LogicalKeyboardKey.keyX);
      await chord(tester, LogicalKeyboardKey.keyA);
      put.complete();
      await tester.pump();
      expect(clipboard == window, isTrue);
      expect(await draft.snapshot() == source, isTrue);
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(await draft.snapshot() == window, isTrue);
      expect(draft.pageCount, 1);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Paste waits for the preceding full-document Copy to reach the clipboard',
    (tester) async {
      final source = 'original' * 4000;
      final draft = SystemPromptDraft(source);
      final focus = FocusNode();
      addTearDown(draft.dispose);
      addTearDown(focus.dispose);
      await show(tester, draft, focus);
      final put = Completer<void>();
      var clipboard = 'previous clipboard', reads = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            await put.future;
            clipboard = (call.arguments as Map)['text'] as String;
          }
          if (call.method == 'Clipboard.getData') {
            reads++;
            return {'text': clipboard};
          }
          return null;
        },
      );
      await chord(tester, LogicalKeyboardKey.keyA);
      await chord(tester, LogicalKeyboardKey.keyC);
      await chord(tester, LogicalKeyboardKey.keyV);
      expect(reads, 0);
      put.complete();
      await tester.pump();
      expect(reads, 1);
      expect(await draft.snapshot() == source, isTrue);
      expect(draft.field.selection.isCollapsed, isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('a paste that creates the first page boundary is undoable', (
    tester,
  ) async {
    final draft = SystemPromptDraft('old');
    final focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await show(tester, draft, focus);
    final large = 'abc' * 9000;
    await tester.enterText(find.byType(TextField), large);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(draft.pageCount, greaterThan(1));
    await chord(tester, LogicalKeyboardKey.keyZ);
    expect(await draft.snapshot(), 'old');
    await chord(tester, LogicalKeyboardKey.keyZ, shift: true);
    expect(await draft.snapshot() == large, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('automatic splitting waits for an IME composition-only commit', (
    tester,
  ) async {
    final original = 'a' * 16384;
    final draft = SystemPromptDraft(original);
    final focus = FocusNode();
    addTearDown(draft.dispose);
    addTearDown(focus.dispose);
    await show(tester, draft, focus);
    final input = lines(tester);
    final value = TextEditingValue(
      text: '${original}ni',
      selection: TextSelection.collapsed(offset: original.length + 2),
      composing: TextRange(start: original.length, end: original.length + 2),
    );
    input.editDocument(value);
    await tester.pump();
    expect(lines(tester), same(input));
    expect(draft.field.value.composing, value.composing);
    expect(draft.pageCount, 1);
    input.composing = TextRange.empty;
    await tester.pump();
    await tester.pump();
    expect(draft.pageCount, 2);
    expect(await draft.snapshot() == value.text, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'RTL uses bounded paragraphs and preserves the rest of a mixed-ending prompt',
    (tester) async {
      final source = 'مرحبا\r\nabc\n' * 3000;
      final draft = SystemPromptDraft(source);
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SystemPromptEditor(
              draft: draft,
              decoration: const InputDecoration(),
            ),
          ),
        ),
      );
      final field = find.byType(TextField);
      final first = tester.widget<TextField>(field).controller!.text;
      expect(first.length, lessThan(source.length));
      await tester.enterText(field, 'changed\r\n$first');
      expect(await draft.snapshot() == 'changed\r\n$source', isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
