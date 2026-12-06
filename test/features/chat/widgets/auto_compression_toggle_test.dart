import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/models/compress_context_options.dart';
import 'package:Kelivo/features/chat/widgets/compress_context_options_dialog.dart';
import 'package:Kelivo/features/chat/widgets/context_management_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import '../../../support/compression_options_pump.dart';
import 'package:Kelivo/features/chat/widgets/compression_notice_banner.dart';
import 'package:Kelivo/core/services/chat/context_compression_service.dart';
import 'package:Kelivo/features/home/widgets/chat_input_bar.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../../../support/business_test_harness.dart';

class _Chat extends ChatService {
  final conversations = {
    'chat': Conversation(id: 'chat', title: 'Chat'),
    'other': Conversation(id: 'other', title: 'Other chat'),
  };

  @override
  Conversation? getConversation(String id) => conversations[id];
}

void main() {
  Future<({SettingsProvider settings, _Chat chat})> pumpControls(
    WidgetTester tester, {
    required bool desktop,
    bool inheritedAuto = false,
    VoidCallback? onCompress,
    ValueChanged<CompressContextOptions>? onOptions,
    bool narrow = false,
  }) async {
    const haptics = MethodChannel('haptic_feedback');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      haptics,
      (_) async => true,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        haptics,
        null,
      ),
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = desktop
        ? const Size(1200, 800)
        : const Size(393, 852);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late SettingsProvider settings;
    late AssistantProvider assistants;
    final chat = _Chat();
    await tester.runAsync(() async {
      final preferences = createBusinessTestPreferences();
      settings = SettingsProvider(preferences);
      assistants = AssistantProvider(preferences: preferences);
      await Future.wait([settings.loaded, assistants.loaded]);
      await settings.setCompressionDefaults(
        CompressionConfig(
          mode: inheritedAuto
              ? AutoCompressionMode.auto
              : AutoCompressionMode.off,
        ),
      );
      await chat.setCompressionOverrides('chat', {
        'templateId': 'code',
        'summaryTokens': 8192,
        'keepRecentUserTurns': 2,
      });
    });
    addTearDown(settings.dispose);
    addTearDown(assistants.dispose);
    addTearDown(chat.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: settings),
          ChangeNotifierProvider.value(value: assistants),
          ChangeNotifierProvider<ChatService>.value(value: chat),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                Future<void> options() async {
                  final result = await showCompressContextOptions(
                    context: context,
                    builder: (sheet) => CompressContextOptionsDialog(
                      sheet: sheet,
                      conversationId: 'chat',
                      loadHistory: () async => CompressionHistory.fromMessages([
                        for (var i = 0; i < 8; i++)
                          ChatMessage(
                            id: 'user-$i',
                            role: 'user',
                            content: 'Turn $i',
                            conversationId: 'chat',
                          ),
                      ], const []),
                    ),
                  );
                  if (result != null) onOptions?.call(result);
                }

                return Align(
                  alignment: Alignment.bottomCenter,
                  child: desktop
                      ? SizedBox(
                          width: narrow ? 300 : null,
                          child: ChatInputBar(
                            supportsReasoning: narrow,
                            showWorkspaceButton: narrow,
                            showToolsButton: narrow,
                            showQuickPhraseButton: narrow,
                            onOpenSkills: narrow ? () {} : null,
                            onPickCamera: narrow ? () {} : null,
                            onOpenSearch: () {},
                            onQuickPhrase: () {},
                            onOpenWorldBook: () {},
                            conversationId: 'chat',
                            onClearContext: () {},
                            onCompressContext: onCompress,
                            onCustomCompress: options,
                          ),
                        )
                      : ContextManagementSheet(
                          conversationId: 'chat',
                          onCompress: onCompress,
                          onCustomCompress: options,
                        ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (settings: settings, chat: chat);
  }

  testWidgets(
    'optional context settings are visible, off by default and saved for this chat',
    (tester) async {
      CompressContextOptions? submitted;
      final fixture = await pumpControls(
        tester,
        desktop: false,
        onOptions: (options) => submitted = options,
      );
      final l = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      Future<void> tap(Finder control) async {
        await tester.ensureVisible(control);
        await settleCompressionOptions(tester);
        await tester.tap(control);
        await settleCompressionOptions(tester);
      }

      Future<void> open() async {
        await tap(find.byTooltip(l.compressionCustomAction));
        await tap(find.text(l.compressionBackgroundAndTools));
      }

      Finder control(String label) => find.byWidgetPredicate(
        (w) => w is IosSwitch && w.semanticLabel == label,
      );
      final labels = [
        l.compressionReference,
        l.compressionInstructionInjections,
        l.compressionToolReferences,
        l.compressionSummaryScan,
      ];
      await open();
      for (final label in labels) {
        expect(tester.widget<IosSwitch>(control(label)).value, isFalse);
      }
      expect(
        tester
            .widget<IosSwitch>(control(l.compressionInstructionInjections))
            .onChanged,
        isNull,
      );
      for (final label in labels) {
        await tap(control(label));
        expect(tester.widget<IosSwitch>(control(label)).value, isTrue);
      }
      await tap(find.byKey(const ValueKey('compression-submit')));
      for (var i = 0; submitted == null && i < 100; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      final changes = {
        'includeReference': true,
        'includeInstructionInjections': true,
        'replaceConsumedTools': true,
        'summaryInWorldBookScan': true,
      };
      expect(submitted, isNotNull);
      final saved = await fixture.chat.compressionOverrides('chat');
      for (final entry in changes.entries) {
        expect(submitted!.settingsOverrides[entry.key], entry.value);
        expect(saved[entry.key], entry.value);
        expect(fixture.settings.compressionDefaults.toJson()[entry.key], false);
      }
      expect(await fixture.chat.compressionOverrides('other'), isEmpty);
      await open();
      for (final label in labels) {
        expect(tester.widget<IosSwitch>(control(label)).value, isTrue);
      }
      await tap(control(l.compressionReference));
      await tap(find.byTooltip(l.statsPageClose));
      expect(
        (await fixture.chat.compressionOverrides('chat'))['includeReference'],
        isTrue,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('global automation choice never submits an unfinished draft', (
    tester,
  ) async {
    final fixture = await pumpControls(tester, desktop: false);
    var submissions = 0;
    final service = fixture.chat.contextCompression;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: fixture.settings),
          ChangeNotifierProvider<ChatService>.value(value: fixture.chat),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: CompressionNoticeBanner(
              conversationId: 'chat',
              hasDraft: true,
              onCompress: (_) async {
                submissions++;
              },
            ),
          ),
        ),
      ),
    );
    final l = AppLocalizations.of(
      tester.element(find.byType(CompressionNoticeBanner)),
    )!;
    const near = CompressionNotice(
      CompressionNoticeKind.nearLimit,
      used: 8200,
      window: 10000,
    );
    service.showNotice('chat', near);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.compressionEnableGlobal));
    for (var i = 0; i < 40 && service.noticeFor('chat') != null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(submissions, 0);
    expect(fixture.settings.compressionDefaults.mode, AutoCompressionMode.auto);
    expect(service.noticeFor('chat'), isNull);
    expect(await fixture.chat.compressionOverrides('other'), isEmpty);
    service.showNotice('chat', near);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.compressionCompressAndSend));
    expect(submissions, 1);
    service.clearNotice('chat', snooze: true);
    service.showNotice(
      'chat',
      const CompressionNotice(
        CompressionNoticeKind.nearLimit,
        used: 8600,
        window: 10000,
      ),
    );
    expect(service.noticeFor('chat'), isNull);
    service.showNotice(
      'chat',
      const CompressionNotice(
        CompressionNoticeKind.nearLimit,
        used: 8700,
        window: 10000,
      ),
    );
    expect(service.noticeFor('chat')?.used, 8700);
  });
  testWidgets(
    'a narrow desktop composer opens compression from its overflow menu',
    (tester) async {
      var calls = 0;
      await pumpControls(
        tester,
        desktop: true,
        narrow: true,
        onCompress: () => calls++,
      );
      final l = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
      expect(find.byTooltip(l.contextManagement), findsNothing);
      await tester.tap(find.byTooltip(l.chatInputBarMoreTooltip).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.contextManagement));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l.compressionQuickAction));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
  for (final desktop in [false, true]) {
    testWidgets(
      'chat mode follows global until overridden desktop=$desktop',
      (tester) async {
        var compressions = 0;
        final fixture = await pumpControls(
          tester,
          desktop: desktop,
          inheritedAuto: true,
          onCompress: () => compressions++,
        );
        final l = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
        Future<void> openMenu() async {
          if (desktop) {
            await tester.tap(find.byTooltip(l.contextManagement));
            await tester.pumpAndSettle();
          }
        }

        await openMenu();
        final toggle = find.text(l.compressionThisChatAuto);
        final visualSwitch = find.byWidgetPredicate(
          (w) => w is IosSwitch && w.semanticLabel == l.compressionThisChatAuto,
        );
        expect(toggle, findsOneWidget);
        expect(find.byTooltip(l.compressionCustomAction), findsOneWidget);
        expect(tester.widget<IosSwitch>(visualSwitch).value, isTrue);
        for (final enabled in [false, true]) {
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          await openMenu();
          expect(tester.widget<IosSwitch>(visualSwitch).value, enabled);
          expect(await fixture.chat.compressionOverrides('chat'), {
            'templateId': 'code',
            if (!enabled) 'mode': 'off',
          });
          expect(
            (await fixture.chat.compressionConfig(
              'other',
              fixture.settings.compressionDefaults,
            )).mode,
            AutoCompressionMode.auto,
          );
        }
        expect(compressions, 0);
        await tester.tap(find.text(l.compressionQuickAction));
        await tester.pumpAndSettle();
        expect(compressions, 1);
        await openMenu();
        await tester.tap(find.byTooltip(l.compressionCustomAction));
        await settleCompressionOptions(tester);
        final form = find.byType(CompressContextOptionsDialog);
        expect(form, findsOneWidget);
        for (final label in [
          l.compressionManualRange,
          l.compressionTemplate,
          l.compressContextModelLabel,
          l.compressionContinueInNewChat,
        ]) {
          expect(
            find.descendant(of: form, matching: find.text(label)),
            findsOneWidget,
          );
        }
        expect(find.descendant(of: form, matching: toggle), findsNothing);
        expect(compressions, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant(
        desktop
            ? {
                TargetPlatform.macOS,
                TargetPlatform.windows,
                TargetPlatform.linux,
              }
            : {TargetPlatform.iOS, TargetPlatform.android},
      ),
    );
  }
}
