import 'package:provider/provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import '../../support/business_test_harness.dart';
import 'dart:async';

import 'package:Kelivo/features/chat/controllers/selection_translation_controller.dart';
import 'package:Kelivo/features/chat/widgets/selection_result_panel.dart';
import 'package:Kelivo/core/models/translation_language.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('selection translation prefers a saved code over a custom name', () {
    final custom = LanguageOption.custom('en');
    final english = supportedLanguages.firstWhere(
      (language) => language.code == 'en',
    );
    final languages = [custom, english];
    expect(selectionTranslationLanguage(languages, 'en'), same(english));
    expect(selectionTranslationLanguage(languages, 'English'), same(english));
    expect(selectionTranslationLanguage(languages, custom.code), same(custom));
  });

  testWidgets(
    'translation states, language change and copy use the current result',
    (tester) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      const customName = '粤语';
      final custom = LanguageOption.custom(customName);
      await settings.setTranslationLanguages(
        visibleCodes: ['zh-CN', custom.code],
        customLanguages: [custom],
      );
      final runs = <StreamController<String>>[];
      final languages = <String>[];
      final clipboardWrite = Completer<void>();
      final haptics = <String>[];
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
          await clipboardWrite.future;
        } else if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      });
      const iosHaptics = MethodChannel('haptic_feedback');
      messenger.setMockMethodCallHandler(iosHaptics, (call) async {
        haptics.add(call.method);
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        messenger.setMockMethodCallHandler(iosHaptics, null);
      });
      final controller = SelectionTranslationController(
        text: 'source',
        cancel: (_) {},
        request: (_, language, id) {
          languages.add(language);
          final stream = StreamController<String>();
          runs.add(stream);
          return stream.stream;
        },
      );
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 392,
                  height: 400,
                  child: SelectionResultPanel(
                    controller: controller,
                    initialLanguage: supportedLanguages.first,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Finder button(String label) => find.text(label);
      await tester.pump();
      expect(find.text('正在翻译…'), findsOneWidget);
      await tester.tap(button('重新生成'));
      await tester.pump();
      expect(languages, ['Simplified Chinese']);
      runs.first.add('部分译文');
      await tester.pump();
      expect(find.text('部分译文'), findsOneWidget);
      await tester.tap(button('重新生成'));
      await tester.pump();
      expect(languages, ['Simplified Chinese']);
      runs.first.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pump();
      runs.last.add('完整译文');
      unawaited(runs.last.close());
      await tester.pumpAndSettle();
      expect(find.text('完整译文'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
      final copyLabel = MaterialLocalizations.of(
        tester.element(find.byType(SelectionResultPanel)),
      ).copyButtonLabel;
      await tester.tap(button(copyLabel));
      await tester.pump();
      expect(copied, '完整译文');
      expect(haptics, isEmpty);
      clipboardWrite.complete();
      await tester.pump();
      expect(haptics, switch (defaultTargetPlatform) {
        TargetPlatform.iOS => ['light'],
        TargetPlatform.android => ['HapticFeedbackType.lightImpact'],
        _ => <String>[],
      });
      await tester.tap(find.text('简体中文'));
      await tester.pumpAndSettle();
      expect(find.text('阿拉伯语'), findsNothing);
      await tester.tap(find.text(customName).last);
      await tester.pump();
      expect(languages.last, customName);
      expect(find.text('完整译文'), findsNothing);
      runs.last.add('New translation');
      unawaited(runs.last.close());
      await tester.pumpAndSettle();
      expect(find.text('New translation'), findsOneWidget);
      await tester.tap(button('重新生成'));
      await tester.pump();
      expect(languages, [
        'Simplified Chinese',
        'Simplified Chinese',
        customName,
        customName,
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      for (final stream in runs) {
        unawaited(stream.close());
      }
      await tester.pump();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );
}
