import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/models/compress_context_options.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/context_compression_task.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/chat/widgets/compress_context_options_dialog.dart';
import 'package:Kelivo/features/chat/widgets/compression_error_notice.dart';
import 'package:Kelivo/features/chat/widgets/context_compression_status.dart';
import 'package:Kelivo/features/chat/widgets/context_operation_actions.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/l10n/app_localizations_en.dart';
import 'package:Kelivo/l10n/app_localizations_zh.dart';
import 'package:Kelivo/shared/widgets/ios_text_button.dart';
import 'package:Kelivo/theme/theme_factory.dart';

import '../../../support/business_test_harness.dart';
import '../../../support/compression_options_pump.dart';

void check(String name, WidgetTesterCallback body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

void main() {
  final en = AppLocalizationsEn();
  final zh = AppLocalizationsZh();

  test(
    'inline diagnostics keep the real origin and recognizable service messages',
    () {
      String label(String error) => compressionErrorLabel(en, error);
      final large = 'x' * 12000;
      for (final (raw, actual) in [
        (
          'HttpException: HTTP 400: {"error":{"message":"[gateway] deployment unavailable"},"metadata":"$large"}',
          '[gateway] deployment unavailable',
        ),
        (
          'HTTP 400: {"metadata":"$large","error":{"message":"model busy"}}',
          'model busy',
        ),
        (
          'HTTP 400: {"detail":[{"msg":"unsupported format"}]}',
          'unsupported format',
        ),
        ('HTTP 400: {"error":{"code":"model_not_found"}}', 'model_not_found'),
      ]) {
        expect(label(raw), '${en.compressionHttpSource(400)} · $actual');
      }
      expect(
        label('HTTP 502: <html>proxy error</html>'),
        '${en.compressionHttpSource(502)} · ${en.compressionHttpUnavailable}',
      );
      expect(
        label('HttpException: Provider error (refused): denied'),
        '${en.compressionProviderSource} · denied',
      );
      for (final reason in [
        'Response blocked (SAFETY): policy',
        'Gemini function call failed (MALFORMED_FUNCTION_CALL)',
        'Invalid JSON: unexpected character',
      ]) {
        expect(
          label('HttpException: $reason'),
          '${en.compressionProviderSource} · $reason',
        );
      }
      const disk =
          'FileSystemException: Cannot open /tmp/context_length_no_model.txt';
      expect(label(disk), '${en.compressionLocalSource} · $disk');
      expect(compressionRecoveryTarget(disk), isNull);
      for (final (kind, expected) in [
        ('connection timeout', en.oauthConnectionTimeout),
        ('send timeout', en.oauthSendTimeout),
        ('receive timeout', en.oauthReceiveTimeout),
        ('bad certificate', en.oauthTlsError),
      ]) {
        final error =
            'ClientException: DioException [$kind]: the request was aborted';
        expect(label(error), '${en.compressionNetworkSource} · $expected');
        expect(compressionRecoveryTarget(error), isNull);
      }
      const oauthNetwork = ProviderOAuthException(
        ProviderOAuthFailure.network,
        stage: ProviderOAuthStage.refreshToken,
        transportFailure: ProviderOAuthTransportFailure.dns,
      );
      expect(
        label(compressionErrorText(oauthNetwork)),
        '${en.compressionNetworkSource} · ${en.oauthDnsError}',
      );
      const auth = ProviderOAuthException(
        ProviderOAuthFailure.requestRejected,
        statusCode: 401,
        message: 'Login expired',
      );
      expect(
        label(compressionErrorText(auth)),
        '${en.compressionHttpSource(401)} · Login expired',
      );
      expect(
        label('Unrecognized fixture'),
        '${en.compressionUnknownSource} · Unrecognized fixture',
      );
    },
  );

  test('empty model output is not treated as a blank summary editor', () {
    for (final l10n in [en, zh]) {
      expect(
        compressionErrorLabel(l10n, StateError('empty_summary').toString()),
        l10n.compressContextEmptySummary,
      );
    }
  });

  test('truncation and refusal have different recovery actions', () {
    var adjusted = false;
    var retried = false;
    for (final reason in ['length', 'max_output_tokens', 'max_tokens']) {
      final actions = compressionRecoveryActions(
        en,
        error: StateError('compression_incomplete:$reason').toString(),
        native: false,
        onRetry: () => retried = true,
        onAdjust: () => adjusted = true,
      );
      expect(actions.first.label, en.compressContextModelLabel);
      actions.first.onTap();
    }
    expect(adjusted, isTrue);
    expect(retried, isFalse);
    for (final reason in [
      'refusal',
      'content_filter',
      'safety',
      'tool_calls',
    ]) {
      expect(
        compressionRecoveryTarget('Bad state: compression_incomplete:$reason'),
        CompressionRecoveryTarget.model,
      );
    }
  });

  test(
    'timeouts and network failures offer retry before changing settings',
    () {
      for (final error in [
        'request_timeout:120000000',
        'SocketException: connection reset',
      ]) {
        final actions = compressionRecoveryActions(
          en,
          error: error,
          native: false,
          onRetry: () {},
          onAdjust: () {},
        );
        expect(actions.first.label, en.compressTaskRetry);
      }
      expect(
        compressionErrorLabel(zh, 'request_timeout:120000000'),
        zh.compressionRequestTimedOut(2),
      );
    },
  );

  test('server-side failures never point at text-only output settings', () {
    expect(
      compressionErrorLabel(
        en,
        'Bad state: native_compaction_input_overridden',
      ),
      '${en.compressionLocalSource} · ${en.compressionNativeInputOverride}',
    );
    expect(
      compressionRecoveryTarget('compression_incomplete:length', native: true),
      isNull,
    );
    expect(
      compressionRecoveryTarget('context_budget_exceeded', native: true),
      CompressionRecoveryTarget.range,
    );
  });

  check(
    'provider reason and status are visible immediately and full error is copyable',
    (tester) async {
      const raw =
          'HTTP 503\n{"error":"upstream overloaded","request_id":"test"}';
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments['text'];
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: CompressionErrorNotice(error: raw)),
        ),
      );
      expect(
        find.text('${en.compressionHttpSource(503)} · upstream overloaded'),
        findsOneWidget,
      );
      expect(find.text(raw), findsNothing);
      expect(find.text(en.startupRecoveryShowDetails), findsNothing);
      await tester.tap(find.byTooltip(en.backupProgressCopyError));
      await tester.pump();
      expect(copied, raw);
      expect(tester.takeException(), isNull);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.macOS]) {
    for (final entry in [
      (
        error: 'compression_incomplete:max_output_tokens',
        label: zh.compressContextModelLabel,
      ),
    ]) {
      check('failure action opens ${entry.error} setting on $platform', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = platform == TargetPlatform.android
            ? const Size(393, 852)
            : const Size(1200, 800);
        late SettingsProvider settings;
        late AssistantProvider assistants;
        final chat = ChatService();
        await tester.runAsync(() async {
          settings = SettingsProvider(createBusinessTestPreferences());
          assistants = AssistantProvider(
            preferences: createBusinessTestPreferences(),
          );
          await Future.wait([settings.loaded, assistants.loaded]);
        });
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          settings.dispose();
          assistants.dispose();
          chat.dispose();
          debugDefaultTargetPlatformOverride = null;
          tester.view.resetDevicePixelRatio();
          tester.view.resetPhysicalSize();
        });
        final before = settings.compressionDefaults.toJson();
        var retries = 0;
        final task = ContextCompressionTask(
          id: 'failed',
          conversationId: 'chat',
          options: const CompressContextOptions(
            mode: CompressContextLimitMode.keepRecent,
            keepUserMessages: 2,
          ),
          phase: CompressionPhase.failed,
        )..error = StateError(entry.error).toString();
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: settings),
              ChangeNotifierProvider.value(value: assistants),
            ],
            child: MaterialApp(
              locale: const Locale('zh'),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: buildLightTheme(null),
              home: Scaffold(
                body: Builder(
                  builder: (context) => Center(
                    child: IosTextButton(
                      label: 'Open',
                      onPressed: () => showContextCompressionMenu(
                        context,
                        chat: chat,
                        task: task,
                        anchor: const Offset(200, 200),
                        onRetry: () => retries++,
                        onAdjust: () => showCompressContextOptions(
                          context: context,
                          builder: (sheet) => CompressContextOptionsDialog(
                            sheet: sheet,
                            initialOptions: task.options,
                            initialError: task.error,
                            loadHistory: () async =>
                                CompressionHistory.fromMessages([
                                  for (var i = 0; i < 10; i++)
                                    ChatMessage(
                                      id: 'u$i',
                                      role: 'user',
                                      content: 'Turn $i',
                                      conversationId: 'chat',
                                    ),
                                ], const []),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(zh.ttsServicesDialogErrorTitle));
        await tester.pumpAndSettle();
        expect(find.text(task.error!), findsOneWidget);
        expect(
          find.byType(BottomSheet),
          platform == TargetPlatform.android ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.text(zh.contextTaskDismiss));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.label));
        await settleCompressionOptions(tester);
        expect(
          find.text(zh.compressContextModelLabel).hitTestable(),
          findsOneWidget,
        );
        expect(settings.compressionDefaults.toJson(), before);
        expect(retries, 0);
        expect(task.phase, CompressionPhase.failed);
        expect(tester.takeException(), isNull);
      });
    }
  }

  test('provider capacity rejection points to the summary model', () {
    const error = 'HttpException: HTTP 400: context_length_exceeded';
    expect(
      compressionErrorLabel(en, error),
      '${en.compressionHttpSource(400)} · context_length_exceeded',
    );
    expect(compressionRecoveryTarget(error), CompressionRecoveryTarget.model);
  });
}
