import 'dart:async';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/core/models/translation_language.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/tts_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/chat/controllers/selection_translation_controller.dart';
import 'package:Kelivo/features/chat/widgets/chat_message_widget.dart';
import 'package:Kelivo/features/chat/widgets/reasoning_translation.dart';
import 'package:Kelivo/features/home/services/tool_approval_service.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/l10n/app_localizations_zh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../support/business_test_harness.dart';

void main() {
  final l = AppLocalizationsZh();
  late SettingsProvider settings;
  late PageStorageBucket bucket;
  late List<StreamController<String>> runs;
  late List<String> cancelled;
  late List<(String, String)> requests;

  Future<void> prepare() async {
    settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    bucket = PageStorageBucket();
    runs = [];
    cancelled = [];
    requests = [];
    addTearDown(settings.dispose);
  }

  Widget host(Widget child) => ChangeNotifierProvider.value(
    value: settings,
    child: MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: PageStorage(bucket: bucket, child: child),
      ),
    ),
  );

  Widget step(String source, {int ordinal = 0}) => ReasoningTranslation(
    stepId: ('m', ordinal),
    source: source,
    createController: () => SelectionTranslationController(
      text: source,
      cancel: cancelled.add,
      request: (text, language, id) {
        requests.add((text, language));
        final stream = StreamController<String>();
        runs.add(stream);
        return stream.stream;
      },
    ),
    builder: (action, result) => SizedBox(
      width: 290,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [action, ?result],
      ),
    ),
  );

  testWidgets(
    'only finished nonempty steps in interactive chat offer translation',
    (tester) async {
      await prepare();
      var message = ChatMessage(
        id: 'm',
        conversationId: 'c',
        role: 'assistant',
        parts: const [
          ReasoningPart('First thought'),
          TextPart('Body'),
          ReasoningPart('Second thought'),
          TextPart('Answer'),
        ],
        translation: '原有正文翻译',
      );
      var bodyTranslations = 0;
      Widget chat({bool interactive = true, List<ReasoningSegment>? steps}) =>
          host(
            MultiProvider(
              providers: [
                ChangeNotifierProvider(
                  create: (_) =>
                      TtsProvider(preferences: createBusinessTestPreferences()),
                ),
                ChangeNotifierProvider(create: (_) => ToolApprovalService()),
                ChangeNotifierProvider(create: (_) => ChatService()),
                ChangeNotifierProvider(
                  create: (_) => AssistantProvider(
                    preferences: createBusinessTestPreferences(),
                  ),
                ),
              ],
              child: SingleChildScrollView(
                child: ChatMessageWidget(
                  message: message,
                  reasoningSegments: steps,
                  showModelIcon: false,
                  onTranslate: interactive ? () => bodyTranslations++ : null,
                ),
              ),
            ),
          );
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      await tester.pumpWidget(
        chat(
          steps: [
            for (final text in ['First thought', 'Second thought'])
              ReasoningSegment(
                text: text,
                expanded: false,
                loading: false,
                startAt: now,
                finishedAt: now.add(const Duration(seconds: 31)),
              ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReasoningTranslation), findsNothing);
      await settings.setShowThinkingTranslation(true);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ReasoningTranslation>(find.byType(ReasoningTranslation))
            .map((t) => t.source),
        ['First thought', 'Second thought'],
      );
      await tester.tap(find.byTooltip(l.reasoningTranslationStart).first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining(l.homePagePleaseSetupTranslateModel),
        findsOneWidget,
      );
      expect(find.byTooltip(l.retry), findsOneWidget);
      expect(bodyTranslations, 0);
      expect(message.translation, '原有正文翻译');
      expect(find.byTooltip(l.reasoningTranslationStart), findsOneWidget);
      await tester.tap(find.text(l.reasoningTranslationCollapse));
      await tester.pumpAndSettle();
      expect(find.text(l.reasoningTranslationExpand), findsOneWidget);
      await tester.pumpWidget(chat(interactive: false));
      await tester.pumpAndSettle();
      expect(find.byType(ReasoningTranslation), findsNothing);

      for (final input in ['   ', 'Unfinished']) {
        final loading = input == 'Unfinished';
        message = ChatMessage(
          id: 'm2',
          role: 'assistant',
          conversationId: 'c',
          isStreaming: loading,
          parts: [ReasoningPart(input)],
        );
        await tester.pumpWidget(
          chat(
            steps: [
              ReasoningSegment(text: input, expanded: false, loading: loading),
            ],
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(ReasoningTranslation), findsNothing);
      }
      const open =
          '<think>before\n\n```kelivo-ui\nui 1 catalog "kelivo.native/1"\n';
      for (final closed in [false, true]) {
        message = ChatMessage(
          id: 'inline',
          role: 'assistant',
          conversationId: 'c',
          isStreaming: true,
          content: closed ? '$open```\n</think>Answer' : open,
        );
        await tester.pumpWidget(chat());
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(l.chatMessageWidgetDeepThinking), findsOneWidget);
        expect(
          find.byType(ReasoningTranslation),
          closed ? findsOneWidget : findsNothing,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'changing language supersedes a stream and folding preserves the result across recycling',
    (tester) async {
      await prepare();
      await settings.setTranslationLanguages(
        visibleCodes: ['zh-CN', 'ja'],
        customLanguages: [],
      );
      await tester.pumpWidget(host(step('thought')));
      expect(runs, isEmpty);
      await tester.tap(find.byTooltip(l.reasoningTranslationStart));
      runs.single.add('部分');
      await tester.pump();
      expect(find.text('部分'), findsOneWidget);
      await tester.tap(find.text(l.languageDisplaySimplifiedChinese));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.languageDisplayJapanese));
      await tester.pumpAndSettle();
      expect(requests, [
        ('thought', 'Simplified Chinese'),
        ('thought', 'Japanese'),
      ]);
      expect(settings.translateTargetLang, 'ja');
      expect(cancelled, hasLength(1));
      runs.first.add('过期');
      await runs.first.close();
      await tester.tap(find.text(l.reasoningTranslationCollapse));
      await tester.pump();
      runs.last.add('考え');
      await runs.last.close();
      await tester.pump();
      expect(find.text('考え'), findsNothing);
      await tester.pumpWidget(host(const SizedBox.shrink()));
      await tester.pumpWidget(host(step('thought')));
      await tester.tap(find.text(l.reasoningTranslationExpand));
      await tester.pump();
      expect(find.text('考え'), findsOneWidget);
      expect(find.textContaining('过期'), findsNothing);
      expect(runs, hasLength(2));
      await tester.pumpWidget(host(step('different')));
      expect(find.text('考え'), findsNothing);
      expect(find.byTooltip(l.reasoningTranslationStart), findsOneWidget);
    },
    variant: TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets('a renamed custom target can be selected and retried', (
    tester,
  ) async {
    await prepare();
    Future<void> rename(String name) => settings.setTranslationLanguages(
      visibleCodes: ['custom:example'],
      customLanguages: [LanguageOption.custom(name, code: 'custom:example')],
    );
    await rename('粤语');
    await tester.pumpWidget(host(step('thought')));
    await tester.tap(find.byTooltip(l.reasoningTranslationStart));
    runs.last.add('first');
    await runs.last.close();
    await tester.pump();
    await rename('上海话');
    await tester.tap(find.text('粤语'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('上海话'));
    await tester.pumpAndSettle();
    expect(requests.last.$2, '上海话');
    runs.last.add('second');
    await runs.last.close();
    await tester.pump();
    await rename('闽南语');
    await tester.tap(find.byTooltip(l.reasoningTranslationRetry));
    expect(requests.last.$2, '闽南语');
    runs.last.add('third');
    await runs.last.close();
    await tester.pump();
    expect(find.text('third'), findsOneWidget);
  });

  testWidgets('stop, retry and replacement only affect their own step', (
    tester,
  ) async {
    await prepare();
    await tester.pumpWidget(
      host(Column(children: [step('one'), step('two', ordinal: 1)])),
    );
    await tester.tap(find.byTooltip(l.reasoningTranslationStart).first);
    await tester.pump();
    await tester.tap(find.byTooltip(l.reasoningTranslationStart));
    await tester.pump();
    runs.last.addError(StateError('offline'));
    await runs.last.close();
    await tester.pump();
    await tester.tap(find.byTooltip(l.retry));
    await tester.pump();
    await tester.tap(find.byTooltip(l.chatMessageWidgetStopTooltip).first);
    await tester.pump();
    expect(cancelled, hasLength(1));
    runs.first.add('late');
    await runs.first.close();
    runs.last.add('second');
    await runs.last.close();
    await tester.pump();
    expect(find.text('second'), findsOneWidget);
    expect(find.text('late'), findsNothing);
    await tester.tap(find.byTooltip(l.reasoningTranslationRetry));
    await tester.pumpWidget(host(const SizedBox.shrink()));
    expect(cancelled, hasLength(2));
    runs.last.add('unmounted');
    await runs.last.close();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
