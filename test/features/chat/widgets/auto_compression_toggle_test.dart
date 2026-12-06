import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/chat/widgets/compression_controls.dart';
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
            body: Align(
              alignment: Alignment.bottomCenter,
              child: desktop
                  ? ChatInputBar(conversationId: 'chat', onClearContext: () {})
                  : const AutoCompressionControl(conversationId: 'chat'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (settings: settings, chat: chat);
  }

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
  for (final desktop in [false, true]) {
    testWidgets(
      'chat mode follows global until overridden desktop=$desktop',
      (tester) async {
        final fixture = await pumpControls(
          tester,
          desktop: desktop,
          inheritedAuto: true,
        );
        final l = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
        for (final mode in ['off', 'auto', 'inherit']) {
          if (desktop) {
            await tester.tap(find.byTooltip(l.contextManagement));
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text(l.compressionAutoTitle));
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(conversationCompressionModeLabel(l, mode)),
          );
          await tester.pumpAndSettle();
          expect(await fixture.chat.compressionOverrides('chat'), {
            'templateId': 'code',
            if (mode != 'inherit') 'mode': mode,
          });
          expect(
            (await fixture.chat.compressionConfig(
              'other',
              fixture.settings.compressionDefaults,
            )).mode,
            AutoCompressionMode.auto,
          );
        }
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
