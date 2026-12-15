import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/setting/default_model_pane.dart';
import 'package:Kelivo/features/chat/widgets/compression_settings_page.dart';
import 'package:Kelivo/features/chat/widgets/compression_template_library.dart';
import 'package:Kelivo/features/model/pages/default_model_page.dart';
import 'package:Kelivo/features/settings/pages/settings_page.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import '../../../support/business_test_harness.dart';
import '../../../support/compression_options_pump.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'global mode and advanced settings reopen together after a legacy upgrade',
    () async {
      final harness = await createBusinessTestHarness(
        initial: {
          'compression_defaults_v1': '{"mode":"off","summaryTokens":256}',
        },
      );
      final first = SettingsProvider(harness.preferences);
      await first.loaded;
      expect(first.compressionDefaults.mode, AutoCompressionMode.notify);
      await first.setCompressionDefaults(
        first.compressionDefaults.withOverrides({
          'mode': 'auto',
          'triggerInputRatio': .75,
          'confirmMultipleRequests': true,
        }),
      );
      final reopened = SettingsProvider(harness.preferences);
      await reopened.loaded;
      expect(reopened.compressionDefaults.mode, AutoCompressionMode.auto);
      expect(reopened.compressionDefaults.triggerInputRatio, .75);
      expect(reopened.compressionDefaults.confirmMultipleRequests, isTrue);
      first.dispose();
      reopened.dispose();
    },
  );
  for (final (platform, width, desktop) in [
    (TargetPlatform.iOS, 360.0, false),
    (TargetPlatform.macOS, 1000.0, true),
    (TargetPlatform.iOS, 1200.0, true),
  ]) {
    testWidgets(
      'global compression controls on ${platform.name} at width $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const modelId = 'deepseek-v4.1-flash';
        const modelName = 'DeepSeek V4.1 Flash';
        late SettingsProvider settings;
        late ChatService chat;
        await tester.runAsync(() async {
          final harness = await createBusinessTestHarness();
          settings = SettingsProvider(createBusinessTestPreferences());
          chat = ChatService(
            existingRepository: ChatDatabaseRepository(harness.database),
          );
          await settings.loaded;
          await settings.setProviderConfig(
            'preview',
            settings
                .getProviderConfig('preview')
                .copyWith(
                  enabled: true,
                  models: const [modelId, 'unnamed-model'],
                  modelOverrides: const {
                    modelId: {'name': modelName},
                  },
                ),
          );
          await settings.setCompressModel('preview', modelId);
        });
        addTearDown(settings.dispose);
        addTearDown(chat.dispose);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: settings),
              ChangeNotifierProvider.value(value: chat),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: desktop
                  ? const Scaffold(body: DesktopSettingsPage())
                  : const SettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final l = AppLocalizations.of(
          tester.element(find.byType(Scaffold).first),
        )!;
        expect(find.text(l.compressionSettingsTitle), findsNothing);
        await tester.tap(find.text(l.settingsPageDefaultModel));
        await tester.pumpAndSettle();
        final models = find.byType(
          desktop ? DesktopDefaultModelPane : DefaultModelPage,
        );
        final gear = find.byTooltip(l.compressionSettingsTitle);
        await tester.scrollUntilVisible(
          gear,
          220,
          scrollable: find
              .descendant(of: models, matching: find.byType(Scrollable))
              .first,
        );
        expect(find.text(modelName), findsOneWidget);
        await tester.tap(gear);
        await tester.pumpAndSettle();
        final page = find.byType(CompressionSettingsPage);
        Finder onPage(String text) =>
            find.descendant(of: page, matching: find.text(text));
        expect(page, findsOneWidget);
        expect(settings.compressionDefaults.mode, AutoCompressionMode.notify);
        expect(find.text(l.compressContextModelLabel), findsOneWidget);
        expect(onPage(modelName), findsOneWidget);
        expect(
          tester
              .renderObject<RenderParagraph>(onPage(modelName))
              .didExceedMaxLines,
          isFalse,
        );
        expect(onPage(modelId), findsNothing);
        await tester.runAsync(
          () => settings.setCompressModel('preview', 'unnamed-model'),
        );
        await tester.pumpAndSettle();
        expect(onPage('unnamed-model'), findsOneWidget);
        await tester.runAsync(settings.resetCompressModel);
        await tester.pumpAndSettle();
        expect(onPage(l.compressionFollowChat), findsOneWidget);
        await tester.tap(find.text(l.compressionManageTemplates));
        await tester.pumpAndSettle();
        final library = find.byType(CompressionTemplateLibrary);
        expect(library, findsOneWidget);
        final template = find.descendant(
          of: library,
          matching: find.text(l.compressionGeneral),
        );
        for (var i = 0; i < 100 && template.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(template, findsOneWidget);
        await tester.tap(
          find.descendant(
            of: library,
            matching: find.byTooltip(l.statsPageClose),
          ),
        );
        await tester.pumpAndSettle();
        expect(library, findsNothing);
        expect(find.text(l.compressionTrigger), findsNothing);
        expect(find.text(l.compressionAutoNotify), findsNothing);
        await openCompressionChoice<bool>(tester, l.compressionMethod);
        await tester.tap(find.text(l.compressionViaServer));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.nativeEnabled, isTrue);
        expect(find.text(l.compressContextModelLabel), findsNothing);
        await tester.tap(find.text(l.compressionSummaryContent));
        await tester.pumpAndSettle();
        expect(find.text(l.compressionReference), findsNothing);
        expect(find.text(l.compressionSummaryScan), findsOneWidget);
        await openCompressionChoice<bool>(tester, l.compressionMethod);
        await tester.tap(find.text(l.compressionTextSummary));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.nativeEnabled, isFalse);
        expect(find.text(l.compressContextModelLabel), findsOneWidget);
        expect(find.text(l.compressionReference), findsOneWidget);
        await tester.tap(find.text(l.compressionSummaryContent));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.compressionAutoTitle));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.mode, AutoCompressionMode.auto);
        await tester.tap(find.text(l.compressionAutoTitle));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.mode, AutoCompressionMode.notify);
        await tester.tap(find.text(l.compressionAutoTitle));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.compressionAutoRules));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.confirmMultipleRequests, isFalse);
        await tester.ensureVisible(find.text(l.compressionConfirmMultiple));
        await tester.tap(find.text(l.compressionConfirmMultiple));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(l.compressionTrigger));
        await tester.tap(find.text(l.compressionTrigger));
        await tester.pumpAndSettle();
        expect(
          find.byType(BottomSheet),
          desktop ? findsNothing : findsOneWidget,
        );
        await tester.enterText(find.byType(EditableText).hitTestable(), '75');
        await tester.pump();
        await tester.tap(find.text(l.multiKeyPageSave));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.triggerInputRatio, .75);
        expect(settings.compressionDefaults.confirmMultipleRequests, isTrue);
        expect(settings.compressionDefaults.mode, AutoCompressionMode.auto);
        if (desktop) {
          await tester.tap(find.byTooltip(l.commonClose));
        } else {
          await tester.pageBack();
        }
        await tester.pumpAndSettle();
        expect(gear.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
