import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:re_editor/re_editor.dart';

import 'package:Kelivo/core/models/chat_input_data.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/home/widgets/chat_input_bar.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/text_input/message_editing_controller.dart';
import 'package:Kelivo/shared/widgets/long_message_editor.dart';

import '../../../support/business_test_harness.dart';

void main() {
  const desktopPlatforms = TargetPlatformVariant({
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  });

  Future<SettingsProvider> pumpBar(
    WidgetTester tester,
    TextEditingController controller,
    List<ChatInputData> submissions, {
    DesktopSendShortcut shortcut = DesktopSendShortcut.enter,
    bool hasQueuedInput = false,
    ChatInputBarController? mediaController,
  }) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    await settings.setDesktopSendShortcut(shortcut);
    await settings.setEnterToSendOnMobile(false);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(
            value: AssistantProvider(
              preferences: createBusinessTestPreferences(),
            ),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: ChatInputBar(
                controller: controller,
                focusNode: focus,
                hasQueuedInput: hasQueuedInput,
                mediaController: mediaController,
                onSend: (input) async {
                  submissions.add(input);
                  // Retain the draft to detect accidental newlines or a
                  // second submission from the same key press.
                  return ChatInputSubmissionResult.rejected;
                },
              ),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pumpAndSettle();
    return settings;
  }

  Future<void> pressEnter(
    WidgetTester tester, {
    LogicalKeyboardKey key = LogicalKeyboardKey.enter,
    LogicalKeyboardKey? modifier,
  }) async {
    // Flutter's Windows raw-key simulator has no numpad Enter mapping. Use
    // Linux event encoding for that chord while keeping the Windows target.
    final platform =
        defaultTargetPlatform == TargetPlatform.windows &&
            key == LogicalKeyboardKey.numpadEnter
        ? 'linux'
        : null;
    if (modifier != null) {
      await tester.sendKeyDownEvent(modifier, platform: platform);
    }
    await tester.sendKeyEvent(key, platform: platform);
    if (modifier != null) {
      await tester.sendKeyUpEvent(modifier, platform: platform);
    }
    await tester.pumpAndSettle();
  }

  for (final longDraft in [false, true]) {
    final draftLabel = longDraft ? 'long' : 'short';
    final source = longDraft ? 'draft text\n' * 500 : 'draft text';

    for (final shortcut in DesktopSendShortcut.values) {
      testWidgets(
        'desktop ${shortcut.name} shortcut survives resizing ($draftLabel draft)',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(1200, 800);
          addTearDown(tester.view.reset);
          final controller = TextEditingController(text: source);
          addTearDown(controller.dispose);
          final submissions = <ChatInputData>[];
          await pumpBar(tester, controller, submissions, shortcut: shortcut);
          expect(
            find.byType(CodeEditor),
            longDraft ? findsOneWidget : findsNothing,
          );
          final modifier = defaultTargetPlatform == TargetPlatform.macOS
              ? LogicalKeyboardKey.metaLeft
              : LogicalKeyboardKey.controlLeft;
          final modifiedSend = shortcut == DesktopSendShortcut.ctrlEnter;

          // Cross the tablet breakpoint in both directions without replacing
          // the composer, just as dragging a desktop window edge would.
          for (final width in [1200.0, 600.0, 899.0, 900.0, 1200.0]) {
            tester.view.physicalSize = Size(width, 800);
            await tester.pumpAndSettle();
            for (final key in [
              LogicalKeyboardKey.enter,
              LogicalKeyboardKey.numpadEnter,
            ]) {
              controller.value = TextEditingValue(
                text: source,
                selection: TextSelection.collapsed(offset: source.length),
              );
              await tester.pump();
              submissions.clear();
              await pressEnter(
                tester,
                key: key,
                modifier: modifiedSend ? modifier : null,
              );
              expect(submissions, hasLength(1), reason: 'width=$width');
              expect(submissions.single.text, source.trim());
              expect(controller.text, source);

              // The alternate Enter chord must still insert exactly one
              // newline at the caret, without sending the message.
              controller.selection = const TextSelection.collapsed(offset: 5);
              await tester.pump();
              submissions.clear();
              await pressEnter(
                tester,
                key: key,
                modifier: modifiedSend ? null : modifier,
              );
              expect(submissions, isEmpty);
              expect(controller.text, source.replaceRange(5, 5, '\n'));

              controller.value = TextEditingValue(
                text: source,
                selection: const TextSelection(baseOffset: 0, extentOffset: 5),
              );
              await tester.pump();
              await pressEnter(
                tester,
                key: key,
                modifier: LogicalKeyboardKey.shiftLeft,
              );
              expect(submissions, isEmpty);
              expect(controller.text, source.replaceRange(0, 5, '\n'));
            }
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
        variant: desktopPlatforms,
      );
    }

    for (final restoring in [false, true]) {
      for (final shortcut in DesktopSendShortcut.values) {
        testWidgets(
          'desktop ${shortcut.name} keeps ${restoring ? 'restoring' : 'queued'} '
          'draft read-only ($draftLabel draft)',
          (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(600, 800);
            addTearDown(tester.view.reset);
            final value = TextEditingValue(
              text: source,
              selection: const TextSelection(baseOffset: 0, extentOffset: 5),
            );
            final controller = TextEditingController.fromValue(value);
            addTearDown(controller.dispose);
            final submissions = <ChatInputData>[];
            await pumpBar(
              tester,
              controller,
              submissions,
              shortcut: shortcut,
              hasQueuedInput: !restoring,
              mediaController: ChatInputBarController()
                ..restoringDraft = restoring,
            );
            expect(
              tester
                  .widget<LongMessageEditor>(find.byType(LongMessageEditor))
                  .readOnly,
              isTrue,
            );
            for (final width in [600.0, 1200.0]) {
              tester.view.physicalSize = Size(width, 800);
              await tester.pumpAndSettle();
              for (final key in [
                LogicalKeyboardKey.enter,
                LogicalKeyboardKey.numpadEnter,
              ]) {
                for (final modifier in [
                  null,
                  LogicalKeyboardKey.shiftLeft,
                  LogicalKeyboardKey.controlLeft,
                  LogicalKeyboardKey.metaLeft,
                ]) {
                  await pressEnter(tester, key: key, modifier: modifier);
                  expect(controller.text, value.text);
                  expect(controller.selection, value.selection);
                  expect(submissions, isEmpty);
                }
              }
            }
            await tester.pumpWidget(const SizedBox.shrink());
          },
          variant: desktopPlatforms,
        );
      }
    }

    testWidgets(
      'narrow desktop leaves composing Enter to the IME ($draftLabel draft)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(600, 800);
        addTearDown(tester.view.reset);
        final controller = TextEditingController(text: source);
        addTearDown(controller.dispose);
        final submissions = <ChatInputData>[];
        await pumpBar(tester, controller, submissions);
        final composing = TextEditingValue(
          text: 'ni$source',
          selection: const TextSelection.collapsed(offset: 2),
          composing: const TextRange(start: 0, end: 2),
        );
        // The line editor exposes only a local text window to the IME. Set
        // the document value so both renderers start with the same composing
        // range, regardless of the current native window.
        controller.value = composing;
        await tester.pump();
        for (final key in [
          LogicalKeyboardKey.enter,
          LogicalKeyboardKey.numpadEnter,
        ]) {
          await pressEnter(tester, key: key);
          expect(submissions, isEmpty);
          expect(controller.text, composing.text);
          expect(controller.selection, composing.selection);
          expect(controller.value.composing, composing.composing);
        }

        // Once the IME commits the candidate, Enter can send again.
        controller.value = TextEditingValue(
          text: '你$source',
          selection: const TextSelection.collapsed(offset: 1),
        );
        await tester.pump();
        await pressEnter(tester);
        expect(submissions, hasLength(1));
        expect(submissions.single.text, '你$source'.trim());
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: desktopPlatforms,
    );
  }

  for (final longDraft in [false, true]) {
    testWidgets(
      'mobile Enter follows its setting across the tablet breakpoint '
      '(${longDraft ? 'long' : 'short'} draft)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(400, 800);
        addTearDown(tester.view.reset);
        final source = longDraft ? 'draft line\n' * 300 : 'draft line';
        final controller = TextEditingController(text: source);
        addTearDown(controller.dispose);
        final submissions = <ChatInputData>[];
        final settings = await pumpBar(tester, controller, submissions);
        expect(
          find.byType(CodeEditor),
          longDraft ? findsOneWidget : findsNothing,
        );

        for (final enabled in [false, true]) {
          // A conflicting desktop shortcut must have no effect on mobile.
          await settings.setDesktopSendShortcut(
            enabled ? DesktopSendShortcut.ctrlEnter : DesktopSendShortcut.enter,
          );
          await settings.setEnterToSendOnMobile(enabled);
          for (final width in [400.0, 899.0, 900.0, 1200.0, 899.0]) {
            tester.view.physicalSize = Size(width, 800);
            controller.value = TextEditingValue(
              text: source,
              selection: const TextSelection.collapsed(offset: 5),
            );
            final editor = tester.widget<LongMessageEditor>(
              find.byType(LongMessageEditor),
            );
            editor.focusNode!.requestFocus();
            await tester.pumpAndSettle();
            final action = longDraft
                ? tester
                      .widget<CodeEditor>(find.byType(CodeEditor))
                      .textInputAction
                : tester
                      .widget<TextField>(find.byType(TextField))
                      .textInputAction;
            expect(
              action,
              enabled ? TextInputAction.send : TextInputAction.newline,
            );
            submissions.clear();
            final handled = await tester.sendKeyEvent(LogicalKeyboardKey.enter);
            if (!enabled && !longDraft) {
              // The ordinary field lets the IME deliver the editing value.
              expect(handled, isFalse, reason: 'width=$width');
              tester.testTextInput.updateEditingValue(
                controller.value.replaced(controller.selection, '\n'),
              );
            }
            await tester.pumpAndSettle();
            expect(
              submissions.map((e) => e.text),
              enabled ? [source.trim()] : isEmpty,
            );
            expect(
              controller.text,
              enabled ? source : source.replaceRange(5, 5, '\n'),
            );
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }

  testWidgets(
    'mobile chat keeps sentence capitalization when switching editors',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpBar(tester, controller, []);

      void expectSentenceKeyboard() {
        expect(tester.testTextInput.hasAnyClients, isTrue);
        expect(
          tester.testTextInput.setClientArgs?['textCapitalization'],
          TextCapitalization.sentences.toString(),
        );
      }

      expectSentenceKeyboard();
      tester.testTextInput.enterText('lowercase. still lowercase');
      await tester.pumpAndSettle();
      expect(controller.text, 'lowercase. still lowercase');

      final draft = 'draft line\n' * 300;
      controller.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CodeEditor), findsOneWidget);
      expectSentenceKeyboard();

      controller.clear();
      await tester.pumpAndSettle();
      // Check the keyboard requested by the new field on the next tap.
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expectSentenceKeyboard();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'Android native long editor keeps capitalization when updating the IME action',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(899, 800);
      addTearDown(tester.view.reset);
      final document = MessageEditingController(
        text: 'draft line\n' * 300,
        nativeInputEnabled: true,
      );
      Map<Object?, Object?>? nativeConfig;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        document.inputChannel,
        (call) async {
          if (call.method == 'open' || call.method == 'configure') {
            nativeConfig = call.arguments['configuration'] as Map;
          }
          if (call.method == 'close' || call.method == 'flush') {
            return {'revision': 0};
          }
          return null;
        },
      );
      final settings = await pumpBar(tester, document, []);
      expect(
        nativeConfig?['textCapitalization'],
        TextCapitalization.sentences.toString(),
      );
      for (final width in [899.0, 900.0, 1200.0, 899.0]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpAndSettle();
        for (final enabled in [true, false]) {
          await settings.setEnterToSendOnMobile(enabled);
          await tester.pumpAndSettle();
          expect(document.hasNativeInput, isTrue);
          expect(
            nativeConfig?['inputAction'],
            (enabled ? TextInputAction.send : TextInputAction.newline)
                .toString(),
          );
          expect(
            nativeConfig?['textCapitalization'],
            TextCapitalization.sentences.toString(),
          );
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await document.disposeAfterInput();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        document.inputChannel,
        null,
      );
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );
}
