import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/models/compression_config.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/chat/widgets/compression_settings_page.dart';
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
        late SettingsProvider settings;
        await tester.runAsync(() async {
          settings = SettingsProvider(createBusinessTestPreferences());
          await settings.loaded;
        });
        addTearDown(settings.dispose);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: settings,
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(body: CompressionSettingsPage(desktop: desktop)),
            ),
          ),
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(CompressionSettingsPage)),
        )!;
        expect(settings.compressionDefaults.mode, AutoCompressionMode.notify);
        expect(find.text(l.compressContextModelLabel), findsOneWidget);
        expect(find.text(l.compressionManageTemplates), findsOneWidget);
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
        await tester.enterText(find.byType(TextField), '75');
        await tester.pump();
        await tester.tap(find.text(l.multiKeyPageSave));
        await tester.pumpAndSettle();
        expect(settings.compressionDefaults.triggerInputRatio, .75);
        expect(settings.compressionDefaults.confirmMultipleRequests, isTrue);
        expect(settings.compressionDefaults.mode, AutoCompressionMode.auto);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
