import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_model_overrides.dart';
import 'package:Kelivo/desktop/widgets/desktop_select_dropdown.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/media_options_section.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_spec_form_controller.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../../../support/business_test_harness.dart';

Future<ModelSpecFormController> _showMediaOptions(
  WidgetTester tester,
  ProviderConfig config,
  String id,
) async {
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.runAsync(() => settings.loaded);
  addTearDown(settings.dispose);
  final controller = ModelSpecFormController(
    config: config,
    modelKey: id,
    isNew: false,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => MediaOptionsSection(controller: controller),
            ),
          ),
        ),
      ),
    ),
  );
  return controller;
}

void main() {
  testWidgets(
    'Nano Banana 3 exposes native options and explains the variable image count',
    (tester) async {
      const id = 'nano-banana-3';
      final form = await _showMediaOptions(
        tester,
        ProviderConfig.defaultsFor('Gemini').copyWith(models: [id]),
        id,
      );
      expect(find.text('Auto · Gemini generateContent'), findsOneWidget);
      expect(find.text('8K'), findsOneWidget);
      expect(find.text('PNG'), findsOneWidget);
      expect(find.text('JPEG'), findsOneWidget);
      expect(find.text('WEBP'), findsNothing);
      expect(find.textContaining('Gemini may return'), findsOneWidget);
      expect(find.text('Maximum per request'), findsNothing);
      // Only the reference image limit has a stepper.
      expect(find.widgetWithIcon(IosIconButton, Lucide.Plus), findsOneWidget);
      await tester.ensureVisible(find.text('8K'));
      await tester.tap(find.text('8K'));
      await tester.pump();
      expect(form.mediaCapabilities.sizes, ['1K', '2K', '4K']);
      await tester.tap(find.text('8K'));
      await tester.pump();
      expect(form.media.sizes, contains('8K'));
      form.setApiModelId('gemini-nano-banana-2.1');
      await tester.pump();
      expect(find.text('8K'), findsNothing);
      expect(form.mediaCapabilities.sizes, ['1K', '2K', '4K']);
      form.setMediaValue('protocol', MediaApiProtocol.openAiImage.name);
      await tester.pump();
      expect(find.textContaining('Gemini may return'), findsNothing);
      expect(find.text('Maximum per request'), findsOneWidget);
      expect(find.widgetWithIcon(IosIconButton, Lucide.Plus), findsNWidgets(2));
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );

  testWidgets(
    'an unlisted ModelScope image model can save a limit from zero to sixteen',
    (tester) async {
      const id = 'community/qwen-image-edit-2511-custom';
      final config = ProviderConfig.defaultsFor(
        'ModelScope',
      ).copyWith(models: [id]);
      final form = await _showMediaOptions(tester, config, id);
      final field = find
          .ancestor(
            of: find.text('Reference images'),
            matching: find.byType(Column),
          )
          .first;
      Finder button(IconData icon) => find.descendant(
        of: field,
        matching: find.widgetWithIcon(IosIconButton, icon),
      );
      final plus = button(Lucide.Plus);
      final minus = button(Lucide.Minus);
      await tester.ensureVisible(plus);
      expect(form.hasMediaModelData, isFalse);
      expect(form.mediaCapabilities.referenceLimits({}), (min: 0, max: 0));
      expect(tester.widget<IosIconButton>(minus).enabled, isFalse);
      for (var i = 1; i <= 16; i++) {
        await tester.tap(plus);
        await tester.pump();
        expect(form.mediaCapabilities.maxReferenceImages, i);
      }
      expect(tester.widget<IosIconButton>(plus).enabled, isFalse);
      await tester.tap(plus);
      await tester.pump();
      expect(form.media.maxReferences, 16);

      final settings = tester
          .element(find.byType(MediaOptionsSection))
          .read<SettingsProvider>();
      await settings.setProviderConfig(config.id, config);
      expect(await form.save(settings), isTrue);
      final reopened = ModelSpecFormController(
        config: settings.getProviderConfig(config.id),
        modelKey: id,
        isNew: false,
      );
      addTearDown(reopened.dispose);
      expect(reopened.mediaCapabilities.maxReferenceImages, 16);
      reopened.setMediaValue('maxReferences', 0);
      expect(reopened.mediaCapabilities.usesReferenceImages, isFalse);
      expect(reopened.mediaCapabilities.configurableReferences, 16);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets(
    'an imported reference video shows its limit and requires at least one image',
    (tester) async {
      const id = 'fal-ai/veo3.1/reference-to-video';
      final form = await _showMediaOptions(
        tester,
        ProviderConfig.defaultsFor('fal').copyWith(
          models: [id],
          modelOverrides: {
            id: {
              'falEndpoint': {
                'id': id,
                'category': 'image-to-video',
                'output': 'video',
                'fields': {
                  'image_urls': {'array': true, 'required': true},
                },
              },
            },
          },
        ),
        id,
      );
      expect(find.text('Reference images'), findsOneWidget);
      expect(form.mediaCapabilities.referenceLimits({}), (min: 1, max: 3));
      expect(find.textContaining('Set to zero'), findsNothing);
    },
  );

  testWidgets(
    'Kling 4.5 Preview keeps only supported choices after a model change',
    (tester) async {
      const id = 'kling-video-v4.5-preview';
      final config = ProviderConfig.defaultsFor('OpenAI').copyWith(
        baseUrl: 'https://relay.example/v1',
        models: [id],
        modelOverrides: {
          id: {
            'media': {
              'protocol': MediaApiProtocol.klingVideo.name,
              'aspectRatios': ['3:2', '3:4'],
              'durations': [-1, 2, 15],
              'resolutions': ['720p', '4k'],
            },
          },
        },
      );
      final form = await _showMediaOptions(tester, config, id);
      expect(form.mediaCapabilities.aspectRatios, ['3:4']);
      expect(form.mediaCapabilities.durations, [15]);
      expect(form.mediaCapabilities.resolutions, ['1080p', '480p']);
      expect(find.text('3:2'), findsNothing);
      expect(find.text('2:3'), findsNothing);
      expect(find.text('4:3'), findsOneWidget);
      expect(find.text('720p'), findsNothing);
      expect(find.text('4k'), findsNothing);
      expect(find.text('480p'), findsOneWidget);
      await tester.ensureVisible(find.text('1080p'));
      await tester.tap(find.text('1080p'));
      await tester.pump();
      expect(form.mediaCapabilities.resolutions, ['480p']);
      await tester.tap(find.text('480p'));
      await tester.pump();
      expect(form.media.resolutions, ['480p']);
      form.setMediaValue('protocol', MediaApiProtocol.openAiVideo.name);
      await tester.pump();
      expect(find.text('3:2'), findsOneWidget);
      expect(find.text('720p'), findsOneWidget);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.iOS,
    }),
  );

  for (final desktop in [true, false]) {
    testWidgets(
      'the video protocol picker saves a relay choice on ${desktop ? "desktop" : "mobile"}',
      (tester) async {
        final id = desktop ? 'kling-video-v4-flash' : 'MiniMax-H3';
        final protocol = desktop
            ? MediaApiProtocol.klingVideo
            : MediaApiProtocol.miniMaxVideo;
        final cfg = ProviderConfig.defaultsFor(
          'OpenAI',
        ).copyWith(baseUrl: 'https://relay.example/v1', models: [id]);
        final controller = await _showMediaOptions(tester, cfg, id);
        await tester.tap(find.textContaining('Auto · OpenAI Videos'));
        await tester.pumpAndSettle();
        expect(find.text('Kling /kling/v1/videos'), findsOneWidget);
        expect(find.text('MiniMax H3 /minimax/v2'), findsOneWidget);
        final option = find.text(protocol.label);
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(controller.mediaProtocol, protocol);
        expect(controller.hasMediaModelData, isTrue);
        expect(
          controller.mediaCapabilities.resolutions,
          desktop ? ['720p'] : ['768p', '2K'],
        );
        final settings = tester
            .element(find.byType(MediaOptionsSection))
            .read<SettingsProvider>();
        await settings.setProviderConfig(cfg.id, cfg);
        expect(await controller.save(settings), isTrue);
        final saved = settings.getProviderConfig(cfg.id).modelOverrides[id];
        expect(MediaModelOverrides.fromModelOverride(saved).protocol, protocol);
      },
      variant: TargetPlatformVariant({
        desktop ? TargetPlatform.windows : TargetPlatform.iOS,
      }),
    );

    testWidgets(
      'selecting an image protocol in the ${desktop ? "desktop dropdown" : "mobile sheet"}',
      (tester) async {
        final controller = await _showMediaOptions(
          tester,
          ProviderConfig.defaultsFor('OpenAI'),
          'gpt-image-1',
        );
        final dropdown = find.byType(DesktopSelectDropdown<MediaApiProtocol>);
        expect(dropdown, desktop ? findsOneWidget : findsNothing);
        final automaticRoute = find.text('Auto · OpenAI Images');
        expect(automaticRoute, findsOneWidget);
        await tester.tap(desktop ? dropdown : automaticRoute);
        await tester.pumpAndSettle();
        expect(
          find.byType(BottomSheet),
          desktop ? findsNothing : findsOneWidget,
        );
        expect(find.text('OpenAI Videos / Sora'), findsNothing);
        final option = find.text('Gemini generateContent');
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(controller.mediaProtocol, MediaApiProtocol.geminiImage);
        expect(find.text('Gemini generateContent'), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
      },
      variant: TargetPlatformVariant({
        desktop ? TargetPlatform.macOS : TargetPlatform.iOS,
      }),
    );
  }
}
