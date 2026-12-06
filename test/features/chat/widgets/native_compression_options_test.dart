import '../../../support/compression_options_pump.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:Kelivo/shared/widgets/ios_checkbox.dart';
import 'package:Kelivo/core/models/carried_original.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/conversation.dart';
import 'package:Kelivo/core/models/compress_context_options.dart';
import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/chat/widgets/context_dialog.dart';
import 'package:Kelivo/features/chat/widgets/carried_options_section.dart';
import 'package:Kelivo/features/chat/widgets/compress_context_options_dialog.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import '../../../support/business_test_harness.dart';

class _NativeOptionsChat extends ChatService {
  _NativeOptionsChat({required super.existingRepository});
  bool temporary = false;
  @override
  bool isTemporaryConversation(String? id) =>
      temporary || super.isTemporaryConversation(id);
  final _conversations = {
    'c': Conversation(id: 'c', title: 'Current'),
    'other': Conversation(id: 'other', title: 'Other'),
  };
  @override
  Conversation? getConversation(String id) => _conversations[id];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('haptic_feedback'),
          (_) async => null,
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('haptic_feedback'), null);
  });
  const candidate = CarriedOriginal(
    sourceMessageId: 'earlier',
    sourceGroupId: 'earlier',
    sourceVersion: 0,
    contentHash: '',
    text: 'Keep exactly this phrase.',
  );
  const reply = CarriedReply(
    messageIds: ['answer'],
    text: 'Original reply',
    estimatedTokens: 25,
  );
  const preview = CarrySelection(
    items: [candidate],
    rows: [
      CarryRow(
        item: candidate,
        selected: true,
        tokens: 18,
        availableReply: reply,
      ),
    ],
    totalTokens: 18,
  );

  testWidgets(
    'Codex retention survives switching modes and allows deselecting replies',
    (tester) async {
      late SettingsProvider settings;
      late AssistantProvider assistants;
      await tester.runAsync(() async {
        final harness = await createBusinessTestHarness();
        settings = SettingsProvider(harness.preferences);
        assistants = AssistantProvider(preferences: harness.preferences);
        await Future.wait([settings.loaded, assistants.loaded]);
        await settings.setProviderConfig(
          'codex',
          ProviderConfig(
            id: 'codex',
            name: 'Codex',
            enabled: true,
            apiKey: '',
            baseUrl: OAuthProvider.chatgpt.baseUrl,
            oauthProvider: OAuthProvider.chatgpt,
            models: const ['chat-model'],
          ),
        );
        await settings.setCurrentModel('codex', 'chat-model');
      });
      addTearDown(settings.dispose);
      addTearDown(assistants.dispose);
      late CompressContextOptions lastPreview;
      var previewReads = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: assistants),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: CompressContextOptionsDialog(
                sheet: true,
                initialOptions: const CompressContextOptions(
                  native: true,
                  mode: CompressContextLimitMode.unlimited,
                ),
                loadHistory: () async => CompressionHistory.fromMessages([
                  ChatMessage(
                    id: 'earlier',
                    role: 'user',
                    content: candidate.text,
                    conversationId: 'c',
                  ),
                  ChatMessage(
                    id: 'answer',
                    role: 'assistant',
                    content: reply.text,
                    conversationId: 'c',
                  ),
                ], const []),
                previewCarried: (options, _) async {
                  previewReads++;
                  lastPreview = options;
                  return options.carryReplies.isEmpty
                      ? preview
                      : CarrySelection(
                          items: [candidate.copyWith(reply: reply)],
                          rows: preview.rows,
                          totalTokens: 43,
                        );
                },
              ),
            ),
          ),
        ),
      );
      await settleCompressionOptions(tester);
      final context = tester.element(find.byType(CompressContextOptionsDialog));
      final l = AppLocalizations.of(context)!;
      final model = find.text(l.compressContextModelLabel);
      final selectReplies = find.text(l.compressionCarrySelectAllReplies);
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await settleCompressionOptions(tester);
      }

      expect(previewReads, 0);
      expect(
        tester
            .widget<ContextDialogActionButton>(
              find.byKey(const ValueKey('compression-submit')),
            )
            .onTap,
        isNotNull,
      );
      await toggleCompressionSources(tester);
      expect(previewReads, greaterThan(0));
      await tap(selectReplies);
      expect(lastPreview.carry?.mode, CarryMode.all);
      expect(lastPreview.carryReplies, [candidate.sourceMessageId]);
      await tap(model);
      await tap(find.text(l.compressionChatModel));
      await tap(model);
      await tap(find.text(l.compressionNativeTitle));
      expect(lastPreview.native, isTrue);
      expect(lastPreview.carryReplies, [candidate.sourceMessageId]);
      await tap(find.text(l.compressionCarryDeselectAllReplies));
      expect(lastPreview.carryReplies, isEmpty);
      await tap(selectReplies);
      expect(lastPreview.carryReplies, [candidate.sourceMessageId]);
    },
  );

  for (final mobile in [false, true]) {
    testWidgets('native choice is unrestricted and independent mobile=$mobile', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = mobile
          ? TargetPlatform.iOS
          : TargetPlatform.macOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = mobile
          ? const Size(393, 852)
          : const Size(1200, 900);
      late SettingsProvider settings;
      late AssistantProvider assistants;
      late ChatService chat;
      late String conversationId;
      var previewAttempts = 0;
      final pendingCount = Completer<CarrySelection>();
      final pendingRange = Completer<CarrySelection>();
      final withReply = CarrySelection(
        items: [candidate.copyWith(reply: reply)],
        rows: preview.rows,
        totalTokens: 43,
        overBudget: true,
      );
      await tester.runAsync(() async {
        final harness = await createBusinessTestHarness();
        settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        assistants = AssistantProvider(preferences: harness.preferences);
        await assistants.loaded;
        chat = _NativeOptionsChat(
          existingRepository: ChatDatabaseRepository(harness.database),
        );
        conversationId = 'c';
        await settings.setProviderConfig(
          'private',
          ProviderConfig(
            id: 'private',
            name: 'Self hosted',
            enabled: true,
            baseUrl: 'https://self-hosted.example/api',
            apiKey: 'test',
            models: const [
              'unknown-model',
              'other-chat-model',
              'summary-model',
            ],
            useResponseApi: false,
          ),
        );
        await settings.setCurrentModel('private', 'unknown-model');
        await settings.setCompressionDefaults(
          const CompressionConfig(
            mode: AutoCompressionMode.auto,
            keepRecentUserTurns: 2,
            templateId: 'code',
            providerId: 'private',
            modelId: 'summary-model',
            requestTimeoutMinutes: 7,
          ),
        );
      });
      addTearDown(() {
        settings.dispose();
        assistants.dispose();
        chat.dispose();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugDefaultTargetPlatformOverride = null;
      });
      final original = settings.compressionDefaults.toJson();
      CompressContextOptions? result;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: settings),
            ChangeNotifierProvider.value(value: assistants),
            ChangeNotifierProvider.value(value: chat),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  child: const Text('Open'),
                  onPressed: () async {
                    result = await showCompressContextOptions(
                      context: context,
                      builder: (sheet) => CompressContextOptionsDialog(
                        sheet: sheet,
                        conversationId: conversationId,
                        previewCarried: (options, _) async {
                          if (++previewAttempts == 1) {
                            throw StateError('preview unavailable');
                          }
                          if (options.carryExcluded.isNotEmpty) {
                            return pendingCount.future;
                          }
                          if (options.carry?.count == 1 &&
                              !pendingRange.isCompleted) {
                            return pendingRange.future;
                          }
                          return options.carryReplies.isEmpty
                              ? preview
                              : withReply;
                        },
                        loadHistory: () async =>
                            CompressionHistory.fromMessages([
                              for (var i = 0; i < 10; i++)
                                ChatMessage(
                                  id: 'u$i',
                                  role: 'user',
                                  content: 'Turn $i',
                                  conversationId: conversationId,
                                ),
                            ], const []),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('Open'));
        await settleCompressionOptions(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await settleCompressionOptions(tester);
        if (find
            .text(
              AppLocalizations.of(
                tester.element(find.byType(CompressContextOptionsDialog)),
              )!.compressionSources,
            )
            .evaluate()
            .isNotEmpty) {
          await toggleCompressionSources(tester);
        }
      }

      await open();
      final l10n = AppLocalizations.of(
        tester.element(find.byType(CompressContextOptionsDialog)),
      )!;
      final modelRow = find.text(l10n.compressContextModelLabel);
      bool isNative() =>
          find.text(l10n.compressionViaServer).evaluate().isNotEmpty;
      Finder keep() => find.descendant(
        of: find.widgetWithText(IosFormTextField, l10n.compressionKeepTurns),
        matching: find.byType(TextField),
      );
      Future<void> flip() async {
        final choice = isNative()
            ? 'summary-model'
            : l10n.compressionNativeTitle;
        FocusManager.instance.primaryFocus?.unfocus();
        await settleCompressionOptions(tester);
        await tester.ensureVisible(modelRow);
        await settleCompressionOptions(tester);
        await tester.tap(modelRow);
        await settleCompressionOptions(tester);
        expect(find.text(choice), findsWidgets);
        await tester.ensureVisible(find.text(choice).last);
        await tester.tap(find.text(choice).last);
        await settleCompressionOptions(tester);
      }

      expect(isNative(), isFalse);
      final carryToggle = find.byWidgetPredicate(
        (w) => w is IosSwitch && w.semanticLabel == l10n.compressionCarryTitle,
      );
      expect(find.text(l10n.compressionMore), findsNothing);
      await tester.ensureVisible(carryToggle);
      await tester.tap(carryToggle);
      await settleCompressionOptions(tester);
      expect(
        tester
            .widget<ContextDialogActionButton>(
              find.byKey(const ValueKey('compression-submit')),
            )
            .onTap,
        isNull,
      );
      final retry = find.text(l10n.retry);
      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await settleCompressionOptions(tester);
      expect(
        tester
            .widget<ContextDialogActionButton>(
              find.byKey(const ValueKey('compression-submit')),
            )
            .onTap,
        isNotNull,
      );
      Finder candidateCheck() => find.byWidgetPredicate(
        (w) => w is IosCheckbox && w.semanticLabel == candidate.text,
      );
      await tester.ensureVisible(candidateCheck());
      await tester.tap(candidateCheck());
      await settleCompressionOptions(tester);
      expect(find.text(candidate.text), findsOneWidget);
      expect(tester.widget<IosCheckbox>(candidateCheck()).value, false);
      expect(
        find.text(l10n.compressionCarryPreview(0, 0, '0')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ContextDialogActionButton>(
              find.byKey(const ValueKey('compression-submit')),
            )
            .onTap,
        isNull,
      );
      // Returning to the previous selection while its replacement is pending
      // must keep both the current check mark and the last completed preview.
      await tester.ensureVisible(candidateCheck());
      await settleCompressionOptions(tester);
      await tester.tap(candidateCheck());
      await settleCompressionOptions(tester);
      pendingCount.complete(const CarrySelection());
      await settleCompressionOptions(tester);
      expect(find.text(candidate.text), findsOneWidget);
      expect(tester.widget<IosCheckbox>(candidateCheck()).value, true);
      expect(
        find.text(l10n.compressionCarryPreview(1, 0, '18')),
        findsOneWidget,
      );
      final previousAttempts = previewAttempts;
      await tester.runAsync(
        () => settings.setCurrentModel('private', 'other-chat-model'),
      );
      await settleCompressionOptions(tester);
      expect(previewAttempts, greaterThan(previousAttempts));
      await tester.runAsync(
        () => settings.setCurrentModel('private', 'unknown-model'),
      );
      await settleCompressionOptions(tester);
      final selectReplies = find.text(l10n.compressionCarrySelectAllReplies);
      await tester.ensureVisible(selectReplies);
      await tester.tap(selectReplies);
      await settleCompressionOptions(tester);
      expect(find.text(l10n.compressionCarryOverBudget), findsOneWidget);
      final countField = find.descendant(
        of: find.byType(CarriedOptionsSection),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(countField);
      await tester.enterText(countField, '1');
      await tester.pumpAndSettle();
      expect(candidateCheck(), findsNothing);
      expect(find.text(l10n.compressionCarryOverBudget), findsNothing);
      pendingRange.complete(withReply);
      await settleCompressionOptions(tester);
      expect(find.text(l10n.compressionCarryOverBudget), findsOneWidget);
      await tester.ensureVisible(countField);
      await tester.enterText(countField, '0');
      await tester.pumpAndSettle();
      final footer = find.byKey(const ValueKey('compression-submit'));
      expect(tester.widget<ContextDialogActionButton>(footer).onTap, isNull);
      await toggleCompressionSources(tester);
      expect(tester.widget<ContextDialogActionButton>(footer).onTap, isNotNull);
      await toggleCompressionSources(tester);
      await flip();
      expect(find.text(l10n.compressionTemplate), findsNothing);
      expect(find.text(l10n.compressionMore), findsNothing);
      expect(isNative(), isTrue);
      await tester.ensureVisible(keep());
      await tester.enterText(keep(), '');
      await flip(); // Invalid native draft must still allow returning to text.
      expect(tester.widget<TextField>(keep()).controller!.text, '2');
      expect(find.text(l10n.compressionCarryOverBudget), findsOneWidget);
      await flip();
      await tester.ensureVisible(keep());
      await tester.enterText(keep(), '3');
      expect(find.text(l10n.compressionTrigger), findsNothing);
      expect(find.text(l10n.compressionRequestTimeout), findsNothing);
      final scope = find.byKey(const ValueKey('compression-range'));
      await tester.ensureVisible(scope);
      await settleCompressionOptions(tester);
      await tester.tap(scope);
      await settleCompressionOptions(tester);
      expect(find.text(l10n.compressionScopeKeepHint), findsNothing);
      expect(find.text(l10n.compressionNativeScopeHint), findsNothing);
      expect(
        find.text(l10n.compressContextUnlimited).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.text(l10n.compressContextKeepRecent).hitTestable(),
        findsNothing,
      );
      await tester.tap(find.text(l10n.compressContextUnlimited).last);
      await settleCompressionOptions(tester);
      await tester.tap(find.text(l10n.compressContextStartButton));
      for (var i = 0; i < 100 && result == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settleCompressionOptions(tester);
      expect(result!.native, isTrue);
      expect(result!.carryReplies, isEmpty);
      expect(result!.mode, CompressContextLimitMode.unlimited);
      expect(settings.nativeCompression.enabled, isTrue);
      expect(settings.nativeCompression.allHistory, isTrue);
      expect(settings.nativeCompression.keepUserTurns, 3);
      expect(settings.compressionDefaults.toJson(), original);
      await tester.runAsync(() async {
        final config = await chat.compressionConfig(
          conversationId,
          settings.compressionDefaults,
        );
        expect(config.nativeEnabled, isTrue);
        expect(config.requestTimeout, const Duration(minutes: 7));
        expect(config.triggerInputRatio, .8);
        expect(config.keepRecentUserTurns, 2);
        expect(
          (await chat.compressionConfig(
            'other',
            settings.compressionDefaults,
          )).nativeEnabled,
          isFalse,
        );
      });
      expect(settings.compressLimitMode, CompressContextLimitMode.keepRecent);
      await open();
      expect(isNative(), isTrue);
      expect(keep(), findsNothing);
      await flip();
      expect(tester.widget<TextField>(keep()).controller!.text, '2');
      expect(find.text(l10n.compressionTemplate), findsOneWidget);
      expect(find.text(l10n.compressionRequestTimeout), findsNothing);
      expect(settings.compressionDefaults.requestTimeoutMinutes, 7);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip(l10n.statsPageClose));
      await settleCompressionOptions(tester);
      conversationId = 'other';
      (chat as _NativeOptionsChat).temporary = true;
      await open();
      expect(isNative(), isFalse);
      await flip();
      final newChat = find.byWidgetPredicate(
        (w) =>
            w is IosSwitch &&
            w.semanticLabel == l10n.compressionContinueInNewChat,
      );
      await tester.ensureVisible(newChat);
      await tester.tap(newChat);
      await settleCompressionOptions(tester);
      expect(
        find.text(l10n.compressionNativeTemporaryCopyHint),
        findsOneWidget,
      );
      expect(find.text(l10n.compressionNativeCopyHint), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
