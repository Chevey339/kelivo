import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/features/chat/widgets/context_number_setting.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/form_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';

void main() {
  testWidgets('a fixed-width input leaves room for a wrapping label', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    const name = 'Single image (MiB)';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IosFormTextField(
            label: name,
            fieldWidth: 110,
            controller: controller,
            keyboardType: TextInputType.number,
          ),
        ),
      ),
    );
    final label = find.text(name);
    final input = find.byType(TextField);
    expect(
      tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
      isFalse,
    );
    expect(tester.getRect(label).right, lessThan(tester.getRect(input).left));
    await tester.enterText(input, '12');
    expect(controller.text, '12');
  });

  for (final (platform, locale, size, scale) in [
    (TargetPlatform.iOS, const Locale('zh'), const Size(402, 874), 1.0),
    (TargetPlatform.android, const Locale('en'), const Size(320, 568), 2.0),
  ]) {
    testWidgets(
      'number sheets show full titles and support editing on ${platform.name}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final changes = <num?>[];
        num? historyLimit = 20;
        late AppLocalizations l10n;
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StatefulBuilder(
              builder: (context, setState) {
                l10n = AppLocalizations.of(context)!;
                return Scaffold(
                  body: ListView(
                    children: [
                      ContextNumberSetting(
                        label: l10n.compressionProviderWindow,
                        hint: l10n.compressionProviderWindowHint,
                        value: null,
                        min: 1,
                        allowEmpty: true,
                        onChanged: (value) async => changes.add(value),
                      ),
                      ContextNumberSetting(
                        label: l10n.imageContextHistoryLimit,
                        clearLabel: l10n.imageContextBudgetOnly,
                        value: historyLimit,
                        min: 1,
                        allowEmpty: true,
                        onChanged: (value) async {
                          changes.add(value);
                          setState(() => historyLimit = value);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );

        final input = find.byType(TextField);
        Future<void> open(String name) async {
          await tester.tap(find.text(name));
          await tester.pumpAndSettle();
          expect(find.byType(BottomSheet), findsOneWidget);
          final label = find.descendant(
            of: find.byType(FormSheet),
            matching: find.text(name),
          );
          expect(
            tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
            isFalse,
          );
          expect(
            tester.getBottomLeft(label).dy,
            lessThan(tester.getTopLeft(input).dy),
          );
          final editable = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(editable.focusNode.hasFocus, isTrue);
          expect(
            editable.controller.selection,
            TextSelection(
              baseOffset: 0,
              extentOffset: editable.controller.text.length,
            ),
          );
        }

        await open(l10n.compressionProviderWindow);
        expect(
          tester.widget<TextField>(input).decoration!.hintText,
          l10n.compressionProviderWindowHint,
        );
        await tester.enterText(input, '-1');
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(changes, isEmpty);
        expect(input, findsOneWidget);
        await tester.enterText(input, '128000');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(changes, [128000]);

        await open(l10n.imageContextHistoryLimit);
        expect(tester.widget<TextField>(input).controller!.text, '20');
        await tester.enterText(input, '7');
        await tester.tap(find.byTooltip(l10n.homePageCancel));
        await tester.pumpAndSettle();
        expect(changes, [128000]);
        await open(l10n.imageContextHistoryLimit);
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(l10n.imageContextBudgetOnly));
        await tester.tap(find.text(l10n.imageContextBudgetOnly));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(changes, [128000, null]);
        for (final text in [
          l10n.imageContextHistoryLimit,
          l10n.imageContextBudgetOnly,
        ]) {
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(text))
                .didExceedMaxLines,
            isFalse,
          );
        }
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
