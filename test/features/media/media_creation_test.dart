import 'dart:convert';
import 'dart:io';

import 'package:Kelivo/core/database/app_database.dart';
import 'package:Kelivo/core/database/business_settings_router.dart';
import 'package:Kelivo/core/database/media_repository.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/message_part.dart';
import 'package:Kelivo/utils/safe_resize_image.dart';
import 'package:Kelivo/utils/sandbox_path_resolver.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/media/media_file_store.dart';
import 'package:Kelivo/core/services/media/media_generation_runner.dart';
import 'package:Kelivo/core/services/media/media_request.dart';
import 'package:Kelivo/desktop/desktop_media_creation_page.dart';
import 'package:Kelivo/desktop/hotkeys/chat_action_bus.dart';
import 'package:Kelivo/features/chat/pages/image_viewer_page.dart';
import 'package:Kelivo/features/chat/widgets/chat_creation_images.dart';
import 'package:Kelivo/features/chat/widgets/timeline_projection.dart';
import 'package:Kelivo/core/services/tools/generate_image_tool.dart';
import 'package:Kelivo/features/settings/widgets/storage_contents_list.dart';
import 'package:Kelivo/core/services/storage/storage_usage_service.dart';
import 'package:Kelivo/features/workspace/widgets/files/file_browser.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/features/media/pages/media_creation_page.dart';
import 'package:Kelivo/features/media/providers/media_creation_controller.dart';
import 'package:Kelivo/features/media/widgets/creation_composer.dart';
import 'package:Kelivo/shared/widgets/configurable_avatar.dart';
import 'package:Kelivo/features/media/widgets/creation_enhancement_panel.dart';
import 'package:Kelivo/features/media/widgets/creation_gallery.dart';
import 'package:Kelivo/features/media/widgets/creation_lightbox.dart';
import 'package:Kelivo/features/media/widgets/creation_timeline.dart';
import 'package:Kelivo/features/media/widgets/creation_topic_card.dart';
import 'package:Kelivo/features/media/widgets/creation_waiting_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        kSecondaryMouseButton,
        kLongPressTimeout,
        kPressTimeout;
import 'package:super_drag_and_drop/super_drag_and_drop.dart' as drag;
import 'package:Kelivo/features/media/widgets/creation_controls.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as image;
import 'package:provider/provider.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../../support/business_test_harness.dart';

const _model = 'gpt-image-2';
final _provider = ProviderConfig(
  id: 'media-fixture',
  name: 'Test Images',
  baseUrl: 'https://images.example.test/v1',
  enabled: true,
  apiKey: 'fixture',
  models: [_model],
);
final _videoProvider = ProviderConfig(
  id: 'video-fixture',
  name: 'Video fixture',
  baseUrl: 'https://api.x.ai/v1',
  enabled: true,
  apiKey: 'fixture',
  models: const ['grok-imagine-video-1.5'],
);

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'creation inherits the Android navigation bar in ${brightness.name} mode',
      (tester) async {
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
        addTearDown(tester.view.resetPadding);
        final overlay = SystemUiOverlayStyle(
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: brightness == Brightness.light
              ? Brightness.dark
              : Brightness.light,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: child!,
            ),
            home: const CreationSurface(child: SizedBox.expand()),
          ),
        );
        expect(SystemChrome.latestStyle, overlay);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets('GPT Image resolution choices follow the selected aspect ratio', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final modelKey = '${_provider.id}::$_model';
    final controller = await _pumpCreationGallery(
      tester,
      desktop: false,
      seedTopic: false,
      initial: {
        BusinessKeyRegistry.creationComposerKey: jsonEncode({
          'image': {
            'model': modelKey,
            'ratio': '1:1',
            'parameters': {
              modelKey: {'size': '1536x1024'},
            },
          },
        }),
      },
    );
    await tester.pumpAndSettle();

    Future<void> tap(String label) async {
      final choice = find.text(label);
      await tester.ensureVisible(choice);
      await tester.runAsync(() async {
        await tester.tap(choice);
        await controller.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
    }

    await tap('1:1 · 1 image');
    expect(find.text('1536x1024'), findsOneWidget);
    expect(controller.parameters['size'], '1536x1024');
    await tester.runAsync(() async {
      const alternate = 'gpt-image-2.5-flare';
      await controller.settings.setProviderConfig(
        _provider.id,
        _provider.copyWith(models: [_model, alternate]),
      );
      final original = controller.model!;
      controller.selectModel(
        controller.models.singleWhere((choice) => choice.spec.id == alternate),
      );
      controller.selectRatio('16:9');
      controller.selectModel(original);
      await controller.preferences.flushPendingWrites();
    });
    await tester.pumpAndSettle();
    expect(controller.ratioFor(null), '16:9');
    expect(controller.parameters.containsKey('size'), isFalse);
    expect(find.text('1536x1024'), findsNothing);
    await tap('4K · 3840×2160');
    expect(controller.parameters['size'], '4K');
    await tap('9:16');
    expect(find.text('4K · 2160×3840'), findsOneWidget);
    expect(find.text('1024x1024'), findsNothing);
    await tap('1:1');
    expect(find.textContaining('4K ·'), findsNothing);
    expect(controller.parameters.containsKey('size'), isFalse);
    await tap('2K · 2048×2048');
    expect(controller.parameters['size'], '2K');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<void> enterCustomSize(
    WidgetTester tester,
    MediaCreationController media,
    String text,
  ) async {
    final input = find.descendant(
      of: find.byKey(const ValueKey('customSize')),
      matching: find.byType(EditableText),
    );
    await tester.showKeyboard(input);
    await tester.runAsync(() async {
      tester
          .state<EditableTextState>(input)
          .updateEditingValue(TextEditingValue(text: text));
      await media.preferences.flushPendingWrites();
    });
    await tester.pump();
  }

  testWidgets('custom OpenAI Images sizes follow the ratio and survive reuse', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const id = 'comfyui-local';
    final modelKey = '${_provider.id}::$id';
    final media = await _pumpCreationGallery(
      tester,
      desktop: false,
      seedTopic: false,
      initial: {
        CreationModelSlot.image.settingKey: modelKey,
        BusinessKeyRegistry.creationComposerKey: jsonEncode({
          'image': {
            'model': '${_provider.id}::$_model',
            'ratio': '16:9',
            'parameters': {
              modelKey: {'size': 'custom', 'customSize': '520x'},
            },
          },
        }),
      },
    );
    await tester.runAsync(() async {
      await media.settings.setProviderConfig(
        _provider.id,
        _provider.copyWith(
          models: [_model, id],
          modelOverrides: {
            id: {
              'type': 'image',
              'media': {
                'protocol': 'openAiImage',
                'aspectRatios': ['1:1', '16:9'],
              },
            },
          },
        ),
      );
    });
    await tester.pumpAndSettle();
    expect(media.model!.key, modelKey);
    expect(media.ratioFor(null), '16:9');
    expect(media.parameters.containsKey('size'), isFalse);
    expect(media.canSubmit(null), isTrue);

    Future<void> tap(String label) async {
      final control = find.text(label);
      await tester.ensureVisible(control);
      await tester.runAsync(() async {
        await tester.tap(control);
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
    }

    await tap('16:9 · 1 image');
    await tap('1:1');
    await tap('1024x1024');
    expect(media.parameters['size'], '1024x1024');
    await tap('16:9');
    expect(media.parameters.containsKey('size'), isFalse);
    expect(find.text('1024x1024'), findsNothing);
    await tap('Custom size');
    expect(media.ratioFor(null), 'auto');
    expect(find.text('1536x1024'), findsNothing);
    expect(media.canSubmit(null), isFalse);
    await enterCustomSize(tester, media, '0x512');
    expect(media.canSubmit(null), isFalse);
    expect(find.textContaining('positive whole numbers'), findsOneWidget);
    await enterCustomSize(tester, media, '520 × 512');
    expect(media.canSubmit(null), isTrue);
    await tester.runAsync(() async {
      media.updatePrompt(null, 'A tree');
      final topic = (await media.submit(null))!;
      final id = media.lastSubmission(topic)!;
      final batch = (await media.runner.repository.batch(id))!;
      final request = MediaRequest.fromBatch(batch);
      expect(request.aspectRatio, 'auto');
      expect(request.parameters['size'], '520x512');
      media.selectRatio('16:9');
      expect(media.parameters.containsKey('size'), isFalse);
      await media.runner.repository
          .watchBatches()
          .firstWhere(
            (rows) => rows.any((row) => row.id == id && !row.status.isActive),
          )
          .timeout(const Duration(seconds: 5));
      media.reuseImageSettings(null, id);
      expect(media.ratioFor(null), 'auto');
      expect(media.parameters['size'], 'custom');
      expect(media.parameters['customSize'], '520x512');

      media.selectModel(media.models.singleWhere((m) => m.spec.id == _model));
      media.selectRatio('16:9');
      await media.settings.setModelEnabled(_provider.id, _model, false);
      expect(media.model!.key, modelKey);
      expect(media.ratioFor(null), '16:9');
      expect(media.parameters.containsKey('size'), isFalse);
      expect(media.parameters['customSize'], '520x512');
      await media.preferences.flushPendingWrites();
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'creation options switch between formats and validate exact pixel sizes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        seedTopic: false,
      );
      await tester.runAsync(() async {
        const id = 'gpt-image-2.6-sunburst';
        await media.settings.setProviderConfig(
          _provider.id,
          _provider.copyWith(models: [id]),
        );
        media.selectModel(
          media.models.singleWhere((choice) => choice.spec.id == id),
        );
        media.selectRatio('1:1');
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        final control = find.text(label).last;
        await tester.ensureVisible(control);
        await tester.runAsync(() async {
          await tester.tap(control);
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
      }

      await tap('1:1 · 1 image');
      expect(find.textContaining('Gemini may return'), findsNothing);
      await tap('Extra high');
      expect(media.parameters['quality'], 'xhigh');
      await tap('GIF');
      expect(find.text('GIF frames'), findsOneWidget);
      expect(find.text('Frame duration (ms)'), findsOneWidget);
      expect(find.text('Output compression'), findsNothing);
      await tap('JPEG');
      expect(find.text('Output compression'), findsOneWidget);
      expect(find.text('GIF frames'), findsNothing);
      await tap('Transparent');
      expect(media.parameters['format'], 'png');
      expect(find.text('SVG'), findsNothing);
      await tap('Custom size');
      expect(media.ratioFor(null), 'auto');
      await enterCustomSize(tester, media, '511x511');
      expect(media.canSubmit(null), isFalse);
      await enterCustomSize(tester, media, '1536×864');
      expect(media.canSubmit(null), isTrue);
      await tester.runAsync(() async {
        final choice = media.model!;
        final id = choice.spec.id;
        final provider = choice.provider;
        await media.settings.setProviderConfig(
          provider.id,
          provider.copyWith(
            modelOverrides: {
              id: {
                'body': [
                  {'key': 'output_format', 'value': 'png'},
                  {'key': 'background', 'value': 'transparent'},
                ],
                'media': {
                  'maxReferences': 0,
                  'extra': {'output_format': 'gif'},
                },
              },
            },
          ),
        );
        media.setParameter('background', null);
        media.setParameter('format', null);
        media.setParameter('customSize', '512x512');
        media.setReferences(null, [const MediaReference('ignored.png')]);
        expect(media.imageFormatsFor(null), ['png', 'webp']);
        expect(
          media.canSubmit(null),
          isFalse,
        ); // Transparent output defaults to PNG.
        media.setParameter('extra', '{"background":"opaque"}');
        expect(media.imageFormatsFor(null), contains('svg'));
        expect(media.canSubmit(null), isTrue); // Model-level GIF default.
        expect(
          media.platformOptionsFor(null).map((p) => p.key),
          contains('frame_count'),
        );
        media.setParameter('format', 'gif');
        media.setParameter('extra', '{"output_format":"png"}');
        expect(media.canSubmit(null), isFalse);
        media.setParameter('format', null);
        media.setParameter(
          'extra',
          '{"output_format":"gif","background":"opaque"}',
        );
        expect(media.canSubmit(null), isTrue);
        media.setReferences(null, []);
        await media.preferences.flushPendingWrites();
      });
      const banana = 'gemini-nano-banana-2.1',
          banana3 = 'nano-banana-3',
          lite = 'gemini-3.1-flash-lite-image';
      await tester.runAsync(() async {
        final google = ProviderConfig.defaultsFor('Gemini').copyWith(
          id: 'gemini-fixture',
          models: [banana, banana3, lite],
          enabled: true,
          apiKey: 'fixture',
        );
        await media.settings.setProviderConfig(google.id, google);
        media.selectModel(
          media.models.singleWhere((choice) => choice.spec.id == banana),
        );
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(find.text('Output compression'), findsNothing);
      expect(find.text('Google Search'), findsOneWidget);
      await tap('Medium');
      await tap('Images and text');
      expect(media.parameters['thinkingLevel'], 'MEDIUM');
      expect(media.parameters['responseModalities'], 'mixed');
      expect(find.text('8K'), findsNothing);
      await tester.runAsync(() async {
        media.selectModel(
          media.models.singleWhere((choice) => choice.spec.id == banana3),
        );
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      await tap('4');
      expect(media.count, 4);
      expect(find.textContaining('Gemini may return'), findsOneWidget);
      expect(find.textContaining('4 requests'), findsNothing);
      await tap('8K');
      await tap('JPEG');
      expect(media.parameters['size'], '8K');
      expect(media.parameters['format'], 'jpeg');
      await tap('Split into layers');
      expect(media.layersFor(null), 'auto');
      expect(media.layersFor('another-topic'), isNull);
      expect(media.referenceLimitFor(null), 1);
      expect(media.canSubmit(null), isFalse);
      expect(find.text('JPEG'), findsNothing);
      expect(find.text('Transparent'), findsNothing);
      await tap('5');
      expect(media.layersFor(null), '5');
      expect(media.count, 4);
      await tap('Generate');
      expect(media.layersFor(null), isNull);
      expect(media.parameters['format'], 'jpeg');
      await tap('Transparent');
      expect(media.parameters['format'], 'png');
      expect(find.text('JPEG'), findsNothing);
      expect(find.text('Google Search'), findsOneWidget);
      await tester.runAsync(() async {
        media.setParameter(
          'extra',
          '{"generationConfig":{"imageConfig":{"background":"OPAQUE"}}}',
        );
        expect(media.imageFormatsFor(null), ['png', 'jpeg']);
        final google = media.model!.provider;
        await media.settings.setProviderConfig(
          google.id,
          google.copyWith(
            modelOverrides: {
              banana3: {
                'media': {
                  'transparent': false,
                  'extra': {
                    'generationConfig': {
                      'imageConfig': {'background': 'TRANSPARENT'},
                    },
                  },
                },
              },
            },
          ),
        );
        expect(media.imageFormatsFor(null), ['png', 'jpeg']);
        media.setParameter('extra', null);
        expect(media.imageFormatsFor(null), ['png']);
        media.setParameter(
          'extra',
          '{"generationConfig":{"imageConfig":{"background":null}}}',
        );
        expect(media.imageFormatsFor(null), ['png', 'jpeg']);
        media.selectModel(
          media.models.singleWhere((choice) => choice.spec.id == lite),
        );
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(find.text('Google Search'), findsNothing);
      expect(find.text('8K'), findsNothing);
      expect(find.text('Transparent'), findsNothing);
      expect(find.text('Split into layers'), findsNothing);
      expect(find.text('Medium'), findsNothing);
      expect(media.parameters.containsKey('thinkingLevel'), isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a reopened creation topic shows all returned images, text and search links',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1150, 820);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _pumpCreationGallery(
        tester,
        desktop: true,
        count: 2,
        batchParameters: const {
          'count': 1,
          '_responseNotes': {
            '0': {
              'text': 'A cloudless lake.',
              'suggestions': {
                'https://www.google.com/search?q=lake': 'Lake weather',
              },
              'sources': {'https://example.org/weather': 'Weather station'},
            },
          },
        },
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mountain trip'));
      await tester.pumpAndSettle();
      expect(find.text('2 images'), findsOneWidget);
      expect(find.byType(CreationArtworkTile), findsNWidgets(2));
      expect(find.text('A cloudless lake.'), findsOneWidget);
      expect(find.text('Lake weather'), findsOneWidget);
      expect(find.text('Weather station'), findsOneWidget);
    },
  );

  testWidgets(
    'chat keeps saved images visible and offers a retry for unfinished layers',
    (tester) async {
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        chatMessageId: 'chat-result',
      );
      await tester.pumpAndSettle();
      expect(find.text('Generate again'), findsNothing);
      final repository = media.runner.repository;
      for (final (status, text) in [
        (GenerationStatus.partial, 'Some results could not be saved'),
        (
          GenerationStatus.interrupted,
          'Generation interrupted when the app closed',
        ),
        (GenerationStatus.cancelled, 'Image creation cancelled'),
      ]) {
        await tester.runAsync(() async {
          await repository.updateBatch(
            'batch',
            GenerationBatchRowsCompanion(status: Value(status)),
          );
          await repository.watchBatches().firstWhere(
            (rows) => rows.single.status == status,
          );
        });
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text('Generate again').hitTestable(), findsOneWidget);
        expect(find.textContaining('Generated 2 images'), findsOneWidget);
        expect(find.byType(CreationFileImage), findsWidgets);
      }
    },
  );

  testWidgets(
    'deleting a creation also removes its mounted legacy chat preview',
    (tester) async {
      final controller = await _pumpCreationGallery(
        tester,
        desktop: false,
        chatMessageId: 'chat-result',
        count: 1,
        chatAttachments: const [
          ImagePart(
            uri: 'kelivo-file:///upload/old.png',
            generationItemId: 'image-0',
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.byType(CreationFileImage), findsWidgets);
      final original = controller.item('image-0')!.path;
      controller.setReferences('draft', [
        const MediaReference('/picked.png'),
        MediaReference(original),
      ]);
      controller.setFrame('draft', MediaReferenceRole.firstFrame, original);
      controller.setPlatformImage('draft', 'model', 'mask', original);
      final relocated = controller.draftFor('draft').relinkImages({
        original: 'new-location.png',
      });
      expect(relocated.references.map((ref) => (ref.path, ref.role)), [
        ('/picked.png', MediaReferenceRole.image),
        ('new-location.png', MediaReferenceRole.image),
        ('new-location.png', MediaReferenceRole.firstFrame),
      ]);
      expect(relocated.platformImages.values, ['new-location.png']);
      await tester.runAsync(() async {
        await controller.runner.repository.deleteItem('image-0');
        await controller.runner.repository.watchItems().firstWhere(
          (items) => items.isEmpty,
        );
      });
      await tester.pumpAndSettle();
      expect(find.byType(CreationFileImage), findsNothing);
      final draft = controller.draftFor('draft');
      expect(draft.references.map((ref) => ref.path), ['/picked.png']);
      expect(draft.platformImages, isEmpty);
      expect(find.text('Image deleted from Creation'), findsOneWidget);
    },
  );

  for (final desktop in [false, true]) {
    testWidgets(
      'reuse inputs from the artwork menu in a topic (desktop=$desktop)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1120, 760)
            : const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          count: 1,
          withReferences: true,
          withNotifications: true,
          batchParameters: {
            // Older requests could set an exact size overriding the saved ratio.
            'aspectRatio': desktop ? '9:16' : '1:1',
            'size': desktop ? '4K' : '1536x1024',
            'format': 'webp',
            'output_compression': 75,
            'count': 3,
            'quality': 'high',
            'extra': {'style': 'soft'},
          },
        );
        media.suggestPrompt(null, 'Another draft');
        media.suggestPrompt('topic', 'Old prompt');
        media.setReferences('topic', [
          MediaReference(media.item('image-0')!.path),
        ]);
        final previousDraft = media.draftFor('topic');
        await tester.tap(find.text('Mountain trip').first);
        await tester.pumpAndSettle();
        final tile = find.byType(CreationArtworkTile);
        final point = tester.getTopLeft(tile) + const Offset(24, 24);
        if (desktop) {
          await tester.runAsync(
            () => tester.tapAt(
              point,
              kind: PointerDeviceKind.mouse,
              buttons: kSecondaryMouseButton,
            ),
          );
        } else {
          await tester.runAsync(() async {
            final touch = await tester.startGesture(point);
            await Future<void>.delayed(kLongPressTimeout + kPressTimeout);
            await touch.up();
          });
        }
        await tester.pumpAndSettle();
        await tester.runAsync(() => tester.tap(find.text('Reuse inputs')));
        await tester.pumpAndSettle();

        final input = find.descendant(
          of: find.byType(CreationComposer),
          matching: find.byType(EditableText),
        );
        expect(
          tester.widget<EditableText>(input).controller.text,
          'A wide mountain lake',
        );
        expect(media.imageReferences('topic').map((r) => r.path), [
          'kelivo-file:///generations/batch/refs/0.png',
          'kelivo-file:///generations/batch/refs/1.png',
        ]);
        expect(media.draftFor(null).prompt, 'Another draft');
        expect(media.count, 3);
        expect(media.ratioFor('topic'), desktop ? '9:16' : 'auto');
        expect(media.parameters['size'], desktop ? '4K' : 'custom');
        if (!desktop) expect(media.parameters['customSize'], '1536x1024');
        expect(media.parameters['format'], 'webp');
        expect(media.parameters['output_compression'], 75);
        expect(media.parameters['quality'], 'high');
        expect(media.extraParameters, {'style': 'soft'});
        expect(media.batchesFor('topic'), hasLength(1));
        expect(
          find.text('One reference image could not be added to the draft.'),
          findsOneWidget,
        );
        await tester.runAsync(() async {
          await tester.tap(find.text('Undo'));
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(
          tester.widget<EditableText>(input).controller.text,
          'Old prompt',
        );
        expect(media.draftFor('topic'), same(previousDraft));
        expect(media.draftFor(null).prompt, 'Another draft');
        expect(media.ratioFor('topic'), 'auto');
        expect(media.count, 1);
        expect(media.parameters, isEmpty);
        expect(media.batchesFor('topic'), hasLength(1));
        await tester.enterText(input, 'A wide mountain lake at sunset');
        expect(
          media.draftFor('topic').prompt,
          'A wide mountain lake at sunset',
        );
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'tapping a draft reference opens the viewer at that image (desktop=$desktop)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1120, 760)
            : const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          withReferences: true,
        );
        const first = 'kelivo-file:///generations/batch/refs/0.png';
        final root = Directory.systemTemp.createTempSync('creation-reference-');
        addTearDown(() => root.deleteSync(recursive: true));
        final selected = File('${root.path}/images/logo.png');
        final managed = File('${SandboxPathResolver.docsDir!}/images/logo.png');
        for (final file in [selected, managed]) {
          file.parent.createSync(recursive: true);
          File(SandboxPathResolver.resolveForIo(first)!).copySync(file.path);
        }
        final paths = [first, selected.path];
        media.setReferences(null, [
          for (final path in paths) MediaReference(path),
        ]);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey(paths.last)));
        await tester.pumpAndSettle();
        final viewer = tester.widget<ImageViewerPage>(
          find.byType(ImageViewerPage),
        );
        expect(viewer.images, paths);
        expect(viewer.initialIndex, 1);
        final fullImage = tester.widget<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('image-viewer-page-view')),
            matching: find.byKey(ValueKey((selected.path, 0))),
          ),
        );
        final provider = fullImage.image as SafeResizeImage;
        expect((provider.imageProvider as FileImage).file.path, selected.path);
      },
    );

    testWidgets(
      'tapping a reference opens its image and returns to the topic (desktop=$desktop)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1120, 760)
            : const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await _pumpCreationGallery(
          tester,
          desktop: desktop,
          withReferences: true,
        );
        await tester.tap(find.text('Mountain trip').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Reference images 2'));
        await tester.pumpAndSettle();
        final viewer = tester.widget<ImageViewerPage>(
          find.byType(ImageViewerPage),
        );
        expect(viewer.initialIndex, 1);
        expect(viewer.images, hasLength(2));
        Navigator.of(tester.element(find.byType(ImageViewerPage))).pop();
        await tester.pumpAndSettle();
        expect(find.text('A wide mountain lake'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'a video last frame offers Use as reference and hides Reuse inputs',
    (tester) async {
      await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        batchMode: MediaMode.video,
      );
      await tester.tap(find.text('All creations').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(find.byTooltip('More').hitTestable().last),
      );
      await tester.pumpAndSettle();
      expect(find.text('Use as reference'), findsOneWidget);
      expect(find.text('Reuse inputs'), findsNothing);
    },
  );

  testWidgets(
    'deleting a reused batch removes its missing reference snapshots',
    (tester) async {
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        withReferences: true,
      );
      await tester.runAsync(() async {
        media.reuseImageSettings(null, 'batch');
        expect(media.imageReferences(null), hasLength(2));
        await media.deleteBatch(media.batch('batch')!);
        await media.runner.repository.watchBatches().firstWhere(
          (rows) => rows.isEmpty,
        );
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(media.draftFor(null).prompt, 'A wide mountain lake');
      expect(media.imageReferences(null), isEmpty);
    },
  );

  testWidgets('gallery lightbox reuses inputs with the selected image model', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final media = await _pumpCreationGallery(
      tester,
      desktop: false,
      count: 1,
      withReferences: true,
      batchParameters: const {
        'aspectRatio': '9:16',
        'count': 2,
        'size': '4K',
        'quality': 'high',
        'extra': {'source_only': true},
      },
    );
    await tester.runAsync(() async {
      await media.settings.setProviderConfig(
        _provider.id,
        _provider.copyWith(models: [_model, 'dall-e-2']),
      );
      media.selectModel(
        media.models.singleWhere((choice) => choice.spec.id == 'dall-e-2'),
      );
      media.setMode(MediaMode.video);
      media.suggestPrompt('topic', 'Keep the topic draft');
      await media.preferences.flushPendingWrites();
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('All creations').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CreationArtworkTile));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => tester.tap(find.byTooltip('More').hitTestable().last),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.text('Reuse inputs')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(media.mode, MediaMode.image);
    expect(media.model!.spec.id, 'dall-e-2');
    expect(media.ratioFor(null), '1:1');
    expect(media.count, 2);
    expect(media.parameters, isEmpty);
    expect(media.draftFor(null).prompt, 'A wide mountain lake');
    expect(media.draftFor('topic').prompt, 'Keep the topic draft');
    expect(
      AppSnackBarManager().activeToasts.first.notification.onAction,
      isNull,
    );
    expect(media.imageReferences(null), hasLength(2));
    expect(media.canSubmit(null), isFalse);
    media.setReferences(null, media.imageReferences(null).take(1).toList());
    expect(media.canSubmit(null), isTrue);
    AppSnackBarManager().dismissAll();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'gallery undo restores a reference-only video draft after the lightbox closes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        withNotifications: true,
      );
      await tester.runAsync(() async {
        await media.settings.setProviderConfig(
          _videoProvider.id,
          _videoProvider,
        );
        media.selectCount(4);
        media.selectRatio('3:2');
        media.setParameter('quality', 'low');
        media.setMode(MediaMode.video);
        media.setFrame(
          null,
          MediaReferenceRole.firstFrame,
          media.item('image-0')!.path,
        );
        await media.preferences.flushPendingWrites();
      });
      final draft = media.draftFor(null);
      final options = media.preferences.getString(
        BusinessKeyRegistry.creationComposerKey,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('All creations').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => tester.tap(find.byTooltip('More').hitTestable().last),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() => tester.tap(find.text('Reuse inputs')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(find.text('Draft inputs replaced'), findsOneWidget);
      expect(media.mode, MediaMode.image);
      await tester.runAsync(() async {
        await tester.tap(find.text('Undo'));
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(media.mode, MediaMode.video);
      expect(media.draftFor(null), same(draft));
      expect(
        media.preferences.getString(BusinessKeyRegistry.creationComposerKey),
        options,
      );
      expect(media.batchesFor('topic'), hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'reuse leaves empty drafts silent and undo respects later edits',
    (tester) async {
      final media = await _pumpCreationGallery(
        tester,
        desktop: true,
        withNotifications: true,
      );
      final context = tester.element(find.byType(CreationComposer));
      final action = creationReuseSettingsAction(
        context,
        media,
        media.batch('batch')!,
        null,
      );
      Future<void> reuse() async {
        await tester.runAsync(() async {
          action.onTap();
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
      }

      media.updatePrompt(null, '  ');
      media.updatePrompt('topic', 'Separate topic draft');
      await reuse();
      expect(media.draftFor(null).prompt, 'A wide mountain lake');
      expect(find.text('Undo'), findsNothing);
      expect(find.text('Draft inputs replaced'), findsNothing);

      media.updatePrompt(null, '');
      media.setPlatformImage(
        null,
        media.model!.key,
        'mask_url',
        media.item('image-0')!.path,
      );
      final previous = media.draftFor(null);
      await reuse();
      await tester.runAsync(() async {
        media.selectCount(4);
        await tester.tap(find.text('Undo'));
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(media.draftFor(null), same(previous));
      expect(media.count, 4);

      await reuse();
      final input = find.descendant(
        of: find.byType(CreationComposer),
        matching: find.byType(EditableText),
      );
      await tester.enterText(input, 'Keep this newer edit');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(media.draftFor(null).prompt, 'Keep this newer edit');
      expect(media.draftFor('topic').prompt, 'Separate topic draft');
      expect(
        find.text('The draft has changed. Undo is no longer available.'),
        findsOneWidget,
      );
      AppSnackBarManager().dismissAll();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('undo keeps later image settings and explicit mode choices', (
    tester,
  ) async {
    final media = await _pumpCreationGallery(tester, desktop: false, count: 1);
    await tester.runAsync(() async {
      await media.settings.setProviderConfig(_videoProvider.id, _videoProvider);
      media.setMode(MediaMode.video);
      media.setFrame(
        null,
        MediaReferenceRole.firstFrame,
        media.item('image-0')!.path,
      );
      final firstReuse = media.reuseImageSettings(null, 'batch');
      media.selectCount(3);
      expect(firstReuse.undo!(), isTrue);
      expect(media.mode, MediaMode.video);
      expect(media.showsFrames(null), isTrue);
      media.setMode(MediaMode.image);
      expect(media.count, 3);

      media.setMode(MediaMode.video);
      final secondReuse = media.reuseImageSettings(null, 'batch');
      media.setMode(MediaMode.video);
      media.setMode(MediaMode.image);
      expect(secondReuse.undo!(), isTrue);
      expect(media.mode, MediaMode.image);

      media.setMode(MediaMode.video);
      final galleryReuse = media.reuseImageSettings(null, 'batch');
      media.reuseImageSettings('topic', 'batch');
      expect(galleryReuse.undo!(), isTrue);
      expect(media.mode, MediaMode.image);
      await media.preferences.flushPendingWrites();
    });
    await tester.pumpAndSettle();
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  for (final desktop in [false, true]) {
    testWidgets(
      'Add a video link, switch mode and reject incompatible models on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1180, 760)
            : const Size(393, 852);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        const seedance = 'doubao-seedance-2-0-260128';
        const old = 'doubao-seedance-1-0-pro-fast-251015';
        final media = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          seedTopic: false,
        );
        await tester.runAsync(() async {
          final provider = ProviderConfig.defaultsFor('ByteDance').copyWith(
            enabled: true,
            models: [seedance, old],
            baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
          );
          await media.settings.setProviderConfig(provider.id, provider);
          media.setMode(MediaMode.video);
          media.selectModel(
            media.models.firstWhere((m) => m.spec.id == seedance),
          );
          await media.preferences.flushPendingWrites();
        });
        media.suggestPrompt(null, 'Match the motion');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add reference'));
        await tester.pumpAndSettle();
        expect(find.text('Choose video'), findsNothing);
        await tester.tap(find.text('Video URL or asset ID').first);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(EditableText).last,
          'asset://asset-camera',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();
        AppSnackBarManager().dismissAll();
        expect(media.videoReferences(null).single.path, 'asset://asset-camera');
        expect(media.canSubmit(null), isTrue);
        expect(media.enhancementReferencePaths(null), isEmpty);
        expect(
          await media.addReferenceVideos(null, [
            'https://demo.test/second.mp4',
            'https://demo.test/third.mp4',
            'https://demo.test/fourth.mp4',
          ]),
          VideoReferenceError.countOrDuration,
        );
        await tester.runAsync(() async {
          const wan = 'wan3.0-video';
          final cfg = _videoProvider.copyWith(
            baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
            models: [wan],
          );
          await media.settings.setProviderConfig(cfg.id, cfg);
          media.selectModel(media.models.firstWhere((m) => m.spec.id == wan));
          expect(
            media.videoReferenceError(null),
            VideoReferenceError.differentProvider,
          );
          expect(media.canSubmit(null), false);
          media.updatePrompt('another', 'Already typed');
          expect(media.canSubmit('another'), true);
          final probe = media.addReferenceVideos('another', [
            '/missing/example.mp4',
          ]);
          expect(media.canSubmit('another'), isFalse);
          expect(await media.submit('another'), isNull);
          expect(await probe, VideoReferenceError.file);
          expect(media.canSubmit('another'), isTrue);
          media.selectModel(
            media.models.firstWhere((m) => m.spec.id == seedance),
          );
          await media.preferences.flushPendingWrites();
        });
        expect(media.videoReferences(null), hasLength(1));
        media.showFrames(null, true);
        expect(media.canSubmit(null), isFalse);
        media.setFrame(null, MediaReferenceRole.firstFrame, 'frame.png');
        expect(media.canSubmit(null), isTrue);
        expect(media.enhancementReferencePaths(null), ['frame.png']);
        media.showFrames(null, false);
        await tester.runAsync(() async {
          media.selectModel(media.models.firstWhere((m) => m.spec.id == old));
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(media.canSubmit(null), isFalse);
        expect(
          media.videoReferenceError(null),
          VideoReferenceError.unsupported,
        );
        media.removeReference(null, media.videoReferences(null).single);
        expect(media.canSubmit(null), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
    testWidgets(
      'Seedance switches reference use and preserves both sets of inputs on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1180, 760)
            : const Size(393, 852);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        const full = 'doubao-seedance-2-5-260628';
        const small = 'doubao-seedance-2-0-260128';
        final controller = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          seedTopic: false,
        );
        await tester.runAsync(() async {
          final cfg = ProviderConfig.defaultsFor(
            'ByteDance',
          ).copyWith(enabled: true, models: [full, small]);
          await controller.settings.setProviderConfig(cfg.id, cfg);
          controller.setMode(MediaMode.video);
          controller.selectModel(
            controller.models.firstWhere((m) => m.spec.id == full),
          );
          controller.selectRatio('9:16');
          await controller.preferences.flushPendingWrites();
        });
        controller.suggestPrompt(null, 'Pan slowly');
        final refs = List.generate(10, (i) => 'ref-$i.png');
        expect(
          controller.addReferencePaths(null, refs),
          CreationReferenceResult.added,
        );
        expect(controller.canSubmit(null), true);
        await tester.pumpAndSettle();
        final imageUseButton = find.byTooltip('Reference mode');
        final frames = find.text('First and last frames');
        if (desktop) {
          final currentUse = find.descendant(
            of: imageUseButton,
            matching: find.text('References'),
          );
          expect(
            tester.getSemantics(currentUse).flagsCollection.isButton,
            true,
          );
          expect(frames, findsNothing);
          await tester.tap(imageUseButton);
          await tester.pumpAndSettle();
          expect(find.text('Up to 10 videos · 30s total'), findsWidgets);
        } else {
          final params = find.textContaining('9:16 ·');
          await tester.tap(params.first);
          await tester.pumpAndSettle();
          expect(find.text('Reference mode'), findsOneWidget);
          expect(find.text('Extra parameters (JSON)'), findsOneWidget);
          expect(find.text('More options'), findsNothing);
        }
        await tester.ensureVisible(frames.first);
        await tester.tap(frames.first);
        await tester.pumpAndSettle();
        expect(controller.showsFrames(null), true);
        expect(controller.canSubmit(null), false);
        controller.setFrame(null, MediaReferenceRole.lastFrame, 'end.png');
        expect(controller.canSubmit(null), false);
        controller.addReferencePaths(null, ['start.png']);
        expect(controller.canSubmit(null), true);
        expect(controller.ratioFor(null), 'auto');
        expect(controller.enhancementReferencePaths(null), [
          'start.png',
          'end.png',
        ]);
        if (desktop) {
          expect(
            find.descendant(of: imageUseButton, matching: frames),
            findsOneWidget,
          );
          await tester.tap(imageUseButton);
          await tester.pumpAndSettle();
          expect(find.text('10 images kept'), findsOneWidget);
        }
        final references = desktop
            ? find.text('References')
            : find.text('References  10');
        await tester.ensureVisible(references.first);
        await tester.tap(references.first);
        await tester.pumpAndSettle();
        expect(controller.ratioFor(null), '9:16');
        expect(controller.enhancementReferencePaths(null), refs);
        if (desktop) {
          expect(
            find.descendant(of: imageUseButton, matching: references),
            findsOneWidget,
          );
          expect(frames, findsNothing);
        }
        await tester.runAsync(() async {
          controller.selectModel(
            controller.models.firstWhere((m) => m.spec.id == small),
          );
          await controller.preferences.flushPendingWrites();
        });
        expect(controller.canSubmit(null), false);
        controller.setReferences(
          null,
          controller.imageReferences(null).take(9).toList(),
        );
        expect(controller.canSubmit(null), true);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  test(
    'sending a first frame keeps unsent video inputs in the topic',
    () async {
      const full = 'doubao-seedance-2-5-260628';
      const firstOnly = 'doubao-seedance-1-0-pro-fast-251015';
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      final provider = ProviderConfig.defaultsFor(
        'ByteDance',
      ).copyWith(enabled: true, models: [full, firstOnly]);
      await settings.setProviderConfig(provider.id, provider);
      final dir = await Directory.systemTemp.createTemp('seedance-draft');
      final before = SandboxPathResolver.docsDir;
      final support = SandboxPathResolver.supportDir;
      SandboxPathResolver.debugSetDirs(docsDir: dir.path);
      addTearDown(
        () => SandboxPathResolver.debugSetDirs(
          docsDir: before,
          supportDir: support,
        ),
      );
      final runner = MediaGenerationRunner(
        repository: MediaRepository(harness.database),
        files: MediaFileStore(
          directory: () async => Directory('${dir.path}/generations'),
        ),
        clientFactory: (_, _) =>
            MockClient((_) async => http.Response('{}', 400)),
      );
      final media = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        media.dispose();
        settings.dispose();
        await runner.shutdown();
        runner.dispose();
        await dir.delete(recursive: true);
      });

      final file = await File(
        '${dir.path}/frame.png',
      ).writeAsBytes(image.encodePng(image.Image(width: 12, height: 8)));
      media.setMode(MediaMode.video);
      media.selectModel(media.models.singleWhere((m) => m.spec.id == full));
      media.addReferencePaths(null, [file.path]);
      await media.addReferenceVideos(null, ['https://example.test/camera.mov']);
      media.setFrame(null, MediaReferenceRole.firstFrame, file.path);
      media.setFrame(null, MediaReferenceRole.lastFrame, file.path);
      media.selectModel(
        media.models.singleWhere((m) => m.spec.id == firstOnly),
      );
      media.updatePrompt(null, 'Pan slowly');

      final topic = (await media.submit(null))!;
      final batch = (await runner.repository.batch(
        media.lastSubmission(topic)!,
      ))!;
      expect(
        MediaReference.forBatch(batch).single.role,
        MediaReferenceRole.firstFrame,
      );
      expect(media.draftFor(null).references, isEmpty);
      expect(media.draftFor(topic).references.map((ref) => ref.role), [
        MediaReferenceRole.image,
        MediaReferenceRole.video,
        MediaReferenceRole.lastFrame,
      ]);
      media.selectModel(media.models.singleWhere((m) => m.spec.id == full));
      media.showFrames(topic, false);
      media.updatePrompt(topic, 'Use the reference image');
      expect(media.enhancementReferencePaths(topic), [file.path]);
      expect(await media.submit(topic), topic);
      expect(
        media.draftFor(topic).references.single.role,
        MediaReferenceRole.lastFrame,
      );
      final lastId = media.lastSubmission(topic)!;
      final batches = await runner.repository
          .watchBatches()
          .firstWhere(
            (rows) => rows.any((b) => b.id == lastId && !b.status.isActive),
          )
          .timeout(const Duration(seconds: 5));
      final current = batches.singleWhere((b) => b.id == lastId);
      expect(current.referencesJson, isNot(contains('example.test')));
      final repeated = await media.repeat(
        current,
        videoLinks: ['https://example.test/new.mov'],
      );
      expect(repeated, isNotNull);
      await repeated!.completed;
      final saved = (await runner.repository.batch(repeated.batchId))!;
      expect(
        MediaReference.forBatch(
          saved,
        ).where((r) => r.isVideo).single.unavailable,
        isTrue,
      );
    },
  );

  test(
    'fal video form and runner enforce required end frames and accept a reference-image list',
    () async {
      const frames = 'studio/paired';
      const references = 'studio/references';
      Map<String, dynamic> override(String id, Map<String, dynamic> fields) => {
        'falEndpoint': {
          'id': id,
          'name': id,
          'category': 'image-to-video',
          'output': 'video',
          'fields': fields,
        },
      };
      final provider = ProviderConfig.defaultsFor('fal').copyWith(
        enabled: true,
        models: [frames, references],
        modelOverrides: {
          frames: override(frames, {
            'prompt': {},
            'first_frame_url': {'required': true},
            'last_frame_url': {'required': true},
          }),
          references: override(references, {
            'prompt': {},
            'image_urls': {
              'required': true,
              'array': true,
              'minItems': 2,
              'maxItems': 3,
            },
          }),
        },
      );
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      await settings.setProviderConfig('fal', provider);
      final runner = MediaGenerationRunner(
        repository: MediaRepository(harness.database),
        files: const MediaFileStore(),
      );
      final controller = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        controller.dispose();
        await runner.shutdown();
        runner.dispose();
        settings.dispose();
      });
      controller.setMode(MediaMode.video);
      controller.selectModel(
        controller
            .modelsFor(MediaMode.video)
            .firstWhere((choice) => choice.spec.id == frames),
      );
      controller.setFrame(null, MediaReferenceRole.firstFrame, 'first.png');
      expect(controller.canSubmit(null), isFalse);
      await expectLater(
        runner.enqueue(
          provider: provider,
          request: const MediaRequest(
            modelId: frames,
            mode: MediaMode.video,
            prompt: 'Movement',
            references: [
              MediaReference('first.png', role: MediaReferenceRole.firstFrame),
            ],
          ),
        ),
        throwsA(
          isA<MediaFailure>().having(
            (err) => err.kind,
            'invalid frames',
            MediaFailureKind.parameters,
          ),
        ),
      );
      controller.setFrame(null, MediaReferenceRole.lastFrame, 'last.png');
      expect(controller.canSubmit(null), isTrue);
      controller.selectModel(
        controller
            .modelsFor(MediaMode.video)
            .firstWhere((choice) => choice.spec.id == references),
      );
      expect(controller.showsFrames(null), isFalse);
      expect(controller.canSubmit(null), isFalse);
      expect(
        controller.addReferencePaths(null, ['one.png', 'two.png']),
        CreationReferenceResult.added,
      );
      expect(controller.canSubmit(null), isTrue);
      expect(controller.enhancementReferencePaths(null), [
        'one.png',
        'two.png',
      ]);
    },
  );

  test(
    'enhancement includes only the selected video model’s reference frames',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      final provider = _videoProvider.copyWith(
        models: const ['grok-imagine-video-1.5', 'grok-imagine-video'],
      );
      await settings.setProviderConfig(provider.id, provider);
      final runner = MediaGenerationRunner(
        repository: MediaRepository(harness.database),
        files: const MediaFileStore(),
      );
      await runner.initialized;
      final controller = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        controller.dispose();
        settings.dispose();
        await runner.shutdown();
        runner.dispose();
      });
      controller.setMode(MediaMode.video);
      controller.selectModel(
        controller.models.singleWhere(
          (model) => model.spec.id == 'grok-imagine-video-1.5',
        ),
      );
      controller.setFrame(null, MediaReferenceRole.firstFrame, '/first.png');
      controller.setFrame(null, MediaReferenceRole.lastFrame, '/last.png');
      expect(controller.enhancementReferencePaths(null), [
        '/first.png',
        '/last.png',
      ]);
      controller.selectModel(
        controller.models.singleWhere(
          (model) => model.spec.id == 'grok-imagine-video',
        ),
      );
      expect(controller.enhancementReferencePaths(null), ['/first.png']);
    },
  );

  test(
    'one TokenDance Qwen topic can generate twice and edit the original',
    () async {
      final harness = await createBusinessTestHarness(
        initial: {BusinessKeyRegistry.creationAutoTitleKey: false},
      );
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      const model = 'qwen-image-2.1-turbo';
      final provider = _provider.copyWith(
        baseUrl: 'https://tokendance.space/gateway/v1',
        models: const [model],
      );
      await settings.setProviderConfig(provider.id, provider);
      final root = await Directory.systemTemp.createTemp('qwen-topic');
      SandboxPathResolver.debugSetDirs(docsDir: root.path);
      final png = image.encodePng(image.Image(width: 24, height: 16));
      final inputs = <List<dynamic>>[];
      final sizes = <Object?>[];
      final repository = MediaRepository(harness.database);
      final runner = MediaGenerationRunner(
        repository: repository,
        files: MediaFileStore(
          directory: () async => Directory('${root.path}/generations'),
        ),
        clientFactory: (_, _) => MockClient((request) async {
          if (request.method == 'GET') return http.Response.bytes(png, 200);
          expect(
            request.url.toString(),
            'https://tokendance.space/gateway/alibaba/api/v1/services/aigc/multimodal-generation/generation',
          );
          final body = jsonDecode(request.body);
          expect(body['model'], model);
          sizes.add(body['parameters']['size']);
          inputs.add(body['input']['messages'].single['content'] as List);
          return http.Response(
            jsonEncode({
              'output': {
                'choices': [
                  {
                    'message': {
                      'content': [
                        {'image': 'https://images.example.test/cup.png'},
                      ],
                    },
                  },
                ],
              },
            }),
            200,
          );
        }),
      );
      final controller = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        controller.dispose();
        await runner.shutdown();
        runner.dispose();
        settings.dispose();
        SandboxPathResolver.debugSetDirs();
        await root.delete(recursive: true);
      });
      Future<GenerationItemRow> output(String topic) async {
        final id = controller.lastSubmission(topic)!;
        await repository
            .watchBatches()
            .firstWhere(
              (rows) => rows.any((b) => b.id == id && !b.status.isActive),
            )
            .timeout(const Duration(seconds: 5));
        expect(
          (await repository.batch(id))!.status,
          GenerationStatus.succeeded,
        );
        return (await repository.itemsForBatch(id)).single;
      }

      controller.updatePrompt(null, 'A ceramic cup');
      final topic = (await controller.submit(null))!;
      final original = await output(topic);
      controller.updatePrompt(topic, 'A different image of a kite');
      expect(await controller.submit(topic), topic);
      await output(topic);
      final edit = await controller.editItem(
        original,
        controller.editingModel(original)!,
        prompt: 'Paint the cup blue',
        ratio: 'auto',
      );
      expect(await edit!.completed, GenerationStatus.succeeded);
      expect(inputs, [
        [
          {'text': 'A ceramic cup'},
        ],
        [
          {'text': 'A different image of a kite'},
        ],
        [
          {'image': 'data:image/png;base64,${base64Encode(png)}'},
          {'text': 'Paint the cup blue'},
        ],
      ]);
      final batches = await repository.watchBatches().first;
      expect(batches, hasLength(3));
      expect(batches.map((batch) => batch.topicId), everyElement(topic));
      final failed = GenerationBatchRowsCompanion.insert(
        id: 'previous-qwen-batch',
        topicId: Value(topic),
        providerId: provider.id,
        modelId: model,
        mode: MediaMode.image,
        source: GenerationSource.workbench,
        status: GenerationStatus.failed,
        prompt: 'A ceramic cup in landscape',
        paramsJson: '{"aspectRatio":"3:2","count":1,"size":"1536x1024"}',
        referencesJson: '[]',
        createdAt: DateTime.now(),
      );
      await repository.enqueue(failed);
      final retry = await runner.retry(failed.id.value, provider);
      expect(await retry!.completed, GenerationStatus.succeeded);
      expect(sizes.last, '1536*1024');
    },
  );

  test(
    'automatic layer splitting ignores the batch target and ends with its draft',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      const model = 'nano-banana-3';
      final google = ProviderConfig.defaultsFor('Gemini').copyWith(
        models: [model],
        enabled: true,
        apiKey: 'fixture',
        modelOverrides: {
          model: {
            'media': {
              'extra': {
                'generationConfig': {
                  'imageConfig': {'background': 'TRANSPARENT'},
                  'responseFormat': {
                    'image': {'mimeType': 'IMAGE_JPEG'},
                  },
                },
              },
            },
          },
        },
      );
      await settings.setProviderConfig(google.id, google);
      final directory = await Directory.systemTemp.createTemp(
        'creation-layers',
      );
      SandboxPathResolver.debugSetDirs(docsDir: directory.path);
      addTearDown(SandboxPathResolver.debugSetDirs);
      final bytes = image.encodePng(image.Image(width: 12, height: 8));
      final original = await File(
        '${directory.path}/original.png',
      ).writeAsBytes(bytes);
      final requests = <Map>[];
      final runner = MediaGenerationRunner(
        repository: MediaRepository(harness.database),
        files: MediaFileStore(
          directory: () async => Directory('${directory.path}/generations'),
        ),
        clientFactory: (_, _) => MockClient((req) async {
          requests.add(jsonDecode(req.body) as Map);
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      for (var i = 0; i < 3; i++)
                        {
                          'inlineData': {
                            'mimeType': 'image/png',
                            'data': base64Encode(bytes),
                          },
                        },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }),
      );
      final controller = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        controller.dispose();
        settings.dispose();
        await runner.shutdown();
        runner.dispose();
        await directory.delete(recursive: true);
      });
      controller.selectModel(
        controller.models.singleWhere((m) => m.spec.id == model),
      );
      controller.selectCount(8);
      controller.selectLayers(null, 'auto');
      expect(await controller.submit(null), isNull);
      controller.addReferencePaths(null, [original.path]);
      final id = await controller.submit(null);
      expect(id, isNotNull);
      final batch =
          (await runner.repository
                  .watchBatches()
                  .firstWhere(
                    (rows) => rows.isNotEmpty && rows.single.finishedAt != null,
                  )
                  .timeout(const Duration(seconds: 5)))
              .single;
      expect(batch.status, GenerationStatus.succeeded);
      expect(batch.prompt, isEmpty);
      expect(MediaRequest.fromBatch(batch).count, 1);
      expect(await runner.repository.itemsForBatch(batch.id), hasLength(3));
      expect(
        requests.single['contents'].single['parts'].first['text'],
        contains('3 to 6'),
      );
      final config = requests.single['generationConfig'];
      expect(config['imageConfig'], isNot(contains('background')));
      expect(config['responseFormat']['image']['mimeType'], 'IMAGE_PNG');
      expect(controller.layersFor(null), isNull);
      expect(controller.layersFor(id), isNull);
      expect(controller.count, 8);
    },
  );

  test(
    'sending creates a named topic and keeps each topic draft separate',
    () async {
      final harness = await createBusinessTestHarness(
        initial: {BusinessKeyRegistry.creationAutoTitleKey: false},
      );
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      await settings.setProviderConfig(_provider.id, _provider);
      final directory = await Directory.systemTemp.createTemp('creation-topic');
      SandboxPathResolver.debugSetDirs(docsDir: directory.path);
      addTearDown(SandboxPathResolver.debugSetDirs);
      final png = base64Encode(
        image.encodePng(image.Image(width: 12, height: 8)),
      );
      final runner = MediaGenerationRunner(
        repository: MediaRepository(harness.database),
        files: MediaFileStore(
          directory: () async => Directory('${directory.path}/generations'),
        ),
        clientFactory: (_, _) => MockClient(
          (_) async => http.Response(
            jsonEncode({
              'data': [
                {'b64_json': png},
              ],
            }),
            200,
          ),
        ),
      );
      final controller = MediaCreationController(
        runner: runner,
        settings: settings,
        preferences: harness.preferences,
      );
      addTearDown(() async {
        controller.dispose();
        settings.dispose();
        await runner.shutdown();
        runner.dispose();
        await directory.delete(recursive: true);
      });

      const prompt = 'A bird perched in a garden tree';
      controller.selectRatio('9:16');
      controller.setParameter('size', '4K');
      controller.updatePrompt(null, prompt);
      final id = (await controller.submit(null))!;
      final topic = (await runner.repository.watchTopics().first).single;
      expect(topic.id, id);
      expect(topic.title, prompt.substring(0, 20));
      expect(topic.titleSource, GenerationTitleSource.prompt);
      expect(controller.draftFor(null).prompt, isEmpty);

      controller.updatePrompt(id, 'Make the light softer');
      controller.updatePrompt(null, 'A separate idea');
      expect(controller.draftFor(id).prompt, 'Make the light softer');
      expect(controller.draftFor(null).prompt, 'A separate idea');

      final batches = await runner.repository
          .watchBatches()
          .firstWhere(
            (rows) => rows.single.status == GenerationStatus.succeeded,
          )
          .timeout(const Duration(seconds: 5));
      expect(batches.single.topicId, id);
      expect(
        await runner.repository.itemsForBatch(batches.single.id),
        hasLength(1),
      );
      final savedBatch = batches.single;
      expect(MediaRequest.fromBatch(savedBatch).parameters['size'], '4K');
      final imageRow = (await runner.repository.itemsForBatch(
        savedBatch.id,
      )).single;
      final favorites = runner.repository.watchItems().firstWhere(
        (rows) => rows.any((row) => row.id == imageRow.id && row.favorite),
      );
      await controller.setFavorite(imageRow.id, true);
      await favorites;
      expect(
        controller
            .galleryItems(CreationGalleryFilter.favorites, 'GARDEN')
            .single
            .id,
        imageRow.id,
      );
      expect(
        controller.galleryItems(CreationGalleryFilter.videos, ''),
        isEmpty,
      );
      expect(
        controller.galleryItems(CreationGalleryFilter.all, 'unmatched'),
        isEmpty,
      );
      expect(controller.coverCells(id).single?.id, imageRow.id);
      await controller.setTopicView(CreationTopicView.covers);
      expect(controller.topicView, CreationTopicView.covers);
      expect(
        harness.preferences.getString(BusinessKeyRegistry.creationTopicViewKey),
        'covers',
      );
      expect(controller.waitGame, CreationWaitGame.random);
      await controller.setWaitGame(CreationWaitGame.off);
      expect(controller.waitGame, CreationWaitGame.off);
      expect(
        harness.preferences.getString(BusinessKeyRegistry.creationWaitGameKey),
        'off',
      );

      final repeat = (await controller.repeat(savedBatch))!;
      expect(await repeat.completed, GenerationStatus.succeeded);
      expect(repeat.batchId, isNot(savedBatch.id));
      final repeated = (await runner.repository.batch(repeat.batchId))!;
      expect(repeated.topicId, id);
      expect(repeated.prompt, savedBatch.prompt);
      expect(repeated.paramsJson, savedBatch.paramsJson);
      await controller.deleteBatch(repeated);
      expect(await runner.repository.batch(repeat.batchId), isNull);
      expect(await runner.repository.batch(savedBatch.id), isNotNull);

      final editingModel = controller.editingModel(imageRow)!;
      final edited = (await controller.editItem(
        imageRow,
        editingModel,
        prompt: 'Make the sky brighter',
        ratio: 'auto',
      ))!;
      expect(await edited.completed, GenerationStatus.succeeded);
      final editRow = (await runner.repository.batch(edited.batchId))!;
      expect(editRow.topicId, id);
      expect(editRow.parentItemId, imageRow.id);
      expect(editRow.source, GenerationSource.edit);
      expect(
        await runner.repository.itemsForBatch(savedBatch.id),
        hasLength(1),
      );

      final db = harness.database;
      final now = DateTime.now();
      await db
          .into(db.conversationRows)
          .insert(
            ConversationRowsCompanion.insert(
              id: 'history',
              title: 'My chat',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db
          .into(db.messageRows)
          .insert(
            MessageRowsCompanion.insert(
              id: 'message',
              conversationId: 'history',
              role: 'user',
              timestamp: now,
              messageOrder: 0,
            ),
          );
      const imageUris = [
        'kelivo-file:///upload/chat.png',
        'https://cdn.example.test/output?sig=fixture',
      ];
      for (final (index, uri) in imageUris.indexed) {
        await db
            .into(db.messagePartRows)
            .insert(
              MessagePartRowsCompanion.insert(
                conversationId: 'history',
                revisionId: 'message',
                ordinal: index,
                kind: 'image',
                payload: ImagePart(uri: uri).encodePayload(),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
      final referenceImages = await runner.repository.recentImages(
        RecentImageSource.all,
        offset: 0,
        limit: 10,
      );
      expect(referenceImages, hasLength(4));
      expect(referenceImages.first.source, RecentImageSource.chat);
      expect(referenceImages.first.title, 'My chat');
      expect(
        referenceImages
            .where((item) => item.source == RecentImageSource.chat)
            .map((item) => item.path),
        unorderedEquals(imageUris),
      );
      expect(
        referenceImages.where(
          (item) => item.source == RecentImageSource.creation,
        ),
        hasLength(2),
      );
      expect(
        await runner.repository.recentImages(
          RecentImageSource.chat,
          offset: 2,
          limit: 1,
        ),
        isEmpty,
      );
      final earlierReuse = controller.reuseImageSettings(id, savedBatch.id);
      final reuse = controller.reuseImageSettings(id, editRow.id);
      expect(earlierReuse.undo!(), isFalse);
      expect(reuse.skippedReferences, 0);
      controller.updatePrompt(id, 'Make the sky blue');
      await controller.submit(id);
      final newId = controller.lastSubmission(id)!;
      final regenerated = await runner.repository
          .watchBatches()
          .map((rows) => rows.singleWhere((row) => row.id == newId))
          .firstWhere((row) => !row.status.isActive)
          .timeout(const Duration(seconds: 5));
      expect(regenerated.status, GenerationStatus.succeeded);
      final reused = MediaRequest.fromBatch(regenerated);
      expect(reused.prompt, 'Make the sky blue');
      expect(reused.references.single.path, imageRow.path);
      expect(reuse.undo!(), isFalse);
      expect(controller.draftFor(id).prompt, isEmpty);
      expect(editRow.prompt, 'Make the sky brighter');

      final keptImage = (await runner.repository.itemsForBatch(newId)).single;
      controller.setReferences(null, [
        MediaReference(imageRow.path),
        MediaReference(keptImage.path),
      ]);
      controller.setPlatformImage(null, _model, 'mask', imageRow.path);
      final galleryReuse = controller.reuseImageSettings(null, savedBatch.id);
      await controller.deleteItem(imageRow);
      await runner.repository.watchItems().firstWhere(
        (rows) => rows.every((row) => row.id != imageRow.id),
      );
      expect(galleryReuse.undo!(), isTrue);
      expect(controller.draftFor(null).prompt, 'A separate idea');
      expect(controller.imageReferences(null).map((ref) => ref.path), [
        keptImage.path,
      ]);
      expect(controller.draftFor(null).platformImages, isEmpty);

      await controller.deleteTopic(id);
      expect(await runner.repository.batch(batches.single.id), isNull);
      expect(await runner.repository.itemsForBatch(batches.single.id), isEmpty);
      expect(
        await Directory(
          '${directory.path}/generations/${batches.single.id}',
        ).exists(),
        isFalse,
      );
    },
  );

  for (final desktop in [false, true]) {
    testWidgets('creation times follow the system clock (desktop=$desktop)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = desktop
          ? const Size(1280, 820)
          : const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final dispatcher = tester.platformDispatcher;
      dispatcher.alwaysUse24HourFormatTestValue = false;
      addTearDown(dispatcher.clearAlwaysUse24HourTestValue);
      final media = await _pumpCreationGallery(
        tester,
        desktop: desktop,
        count: 1,
        laterBatches: 1,
      );
      final repository = media.runner.repository;
      await tester.runAsync(() async {
        await repository.updateBatch(
          'later-1',
          const GenerationBatchRowsCompanion(
            source: Value(GenerationSource.edit),
            parentItemId: Value('image-0'),
          ),
        );
        await repository.watchBatches().firstWhere(
          (rows) => rows.any((row) => row.parentItemId == 'image-0'),
        );
      });
      await tester.tap(find.text('Mountain trip').first);
      await tester.pumpAndSettle();
      expect(find.text('12:01 AM'), findsOneWidget);
      expect(find.text('Edited from 12:00 AM'), findsOneWidget);

      dispatcher.alwaysUse24HourFormatTestValue = true;
      tester.binding.handleMetricsChanged();
      await tester.pumpAndSettle();
      expect(find.text('00:01'), findsOneWidget);
      expect(find.text('Edited from 00:00'), findsOneWidget);
      if (desktop) {
        await tester.tap(find.byType(CreationArtworkTile).first);
        await tester.pumpAndSettle();
        expect(find.textContaining(' · 00:00'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('creation history follows model renames (desktop=$desktop)', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = desktop
          ? const Size(1280, 820)
          : const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: desktop,
        count: 1,
        prompt: desktop ? '' : 'A wide mountain lake',
      );
      await tester.tap(find.text('Mountain trip').first);
      await tester.pumpAndSettle();
      Finder history(String text) => find.descendant(
        of: find.byType(CreationTimeline),
        matching: find.text(text),
      );
      expect(history(_model), findsWidgets);
      const name = 'GPT Image 2';
      await tester.runAsync(
        () => media.settings.setProviderConfig(
          _provider.id,
          _provider.copyWith(
            modelOverrides: {
              _model: {'name': name},
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(history(_model), findsNothing);
      expect(history(name), findsNWidgets(desktop ? 2 : 1));
      expect(media.batch('batch')!.modelId, _model);
      if (desktop) {
        await tester.tap(find.byType(CreationArtworkTile).first);
        await tester.pumpAndSettle();
        expect(find.textContaining(' · $name · '), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  Future<RawImage> decodedImage(WidgetTester tester, Finder parent) async {
    final decoded = find.descendant(
      of: parent,
      matching: find.byWidgetPredicate((w) => w is RawImage && w.image != null),
    );
    for (var i = 0; i < 100 && decoded.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    return tester.widget<RawImage>(decoded);
  }

  testWidgets('creation covers use the saved frame for animated WebP', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('creation-webp-');
    addTearDown(() => dir.deleteSync(recursive: true));
    // Two-frame, 2200 x 2 WebP. Native animated codecs ignore resize targets.
    final file = File('${dir.path}/result.webp')
      ..writeAsBytesSync(
        base64Decode(
          'UklGRoQAAABXRUJQVlA4WAoAAAACAAAAlwgAAQAAQU5JTQYAAAAAAAAAAABBTk1G'
          'KAAAAAAAAAAAAJcIAAEAAGQAAAJWUDhMDwAAAC+XSAAABxD9j/4HIqL/AQBBTk1G'
          'KAAAAAAAAAAAAJcIAAEAAGQAAABWUDhMDwAAAC+XSAAABxDR//4HIqL/AQA=',
        ),
      );
    final thumb = File('${dir.path}/thumb.png')
      ..writeAsBytesSync(image.encodePng(image.Image(width: 512, height: 1)));
    await tester.pumpWidget(
      MaterialApp(
        home: CreationFileImage(file.path, tileThumbnail: thumb.path),
      ),
    );
    final frame = (await decodedImage(tester, find.byType(MaterialApp))).image!;
    expect((frame.width, frame.height), (512, 1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('creation covers choose a bounded source for the physical crop', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final media = await _pumpCreationGallery(
      tester,
      desktop: false,
      portraitTiles: true,
    );
    final item = media.item('image-0')!;
    final covers = find.byType(CreationMediaCover);
    final files = find.descendant(
      of: covers,
      matching: find.byType(CreationFileImage),
    );
    Iterable<String> paths() =>
        tester.widgetList<CreationFileImage>(files).map((image) => image.path);
    // Each half of the wide cover needs more than the thumbnail's 288px width.
    expect(paths(), [item.path, item.path]);
    final image = tester.widget<Image>(
      find.descendant(of: files.first, matching: find.byType(Image)),
    );
    final provider = image.image as SafeResizeImage;
    expect(provider.fit, SafeResizeFit.cover);
    expect(provider.maxPixels, 1024 * 1024);
    final frame = (await decodedImage(tester, files.first)).image!;
    expect(
      frame.width,
      greaterThanOrEqualTo(tester.getSize(files.first).width * 3),
    );
    expect(frame.width, lessThan(item.width!));
    expect(frame.width * frame.height, lessThanOrEqualTo(provider.maxPixels!));

    await tester.runAsync(() => media.setTopicView(CreationTopicView.list));
    await tester.pumpAndSettle();
    expect(paths(), [item.thumbnailPath]);
    await tester.tap(find.text('All creations'));
    await tester.pumpAndSettle();
    // A 328px square still needs the original for a 9:16 crop.
    expect(paths(), [item.path, item.path]);
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(720, 1600);
    await tester.pumpAndSettle();
    expect(paths(), [item.thumbnailPath, item.thumbnailPath]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'desktop gallery opens a filtered lightbox and jumps to its topic',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 820);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _pumpCreationGallery(tester, desktop: true);
      await tester.tap(find.text('All creations'));
      await tester.pumpAndSettle();
      expect(find.byType(CreationArtworkTile), findsNWidgets(2));
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      final stage = find.byType(InteractiveViewer);
      await tester.tapAt(tester.getCenter(find.byTooltip('Previous creation')));
      await tester.pumpAndSettle();
      expect(stage, findsOneWidget);
      for (final point in [
        tester.getCenter(stage),
        tester.getTopLeft(stage) + const Offset(2, 2),
      ]) {
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        expect(stage, findsNothing);
        await tester.tap(find.byType(CreationArtworkTile).first);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Close').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byWidgetPredicate(
          (w) => w is Hero && w.tag.toString().startsWith('creation:'),
          skipOffstage: false,
        ),
        findsNothing,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Show in topic'));
      await tester.pumpAndSettle();
      expect(find.text('A wide mountain lake'), findsOneWidget);
      expect(find.text('Mountain trip'), findsWidgets);
      final topicMenu = find.byTooltip('More').hitTestable().first;
      final buttonBounds = tester.getRect(topicMenu);
      expect(buttonBounds.right, 1280 - 16);
      await tester.tap(topicMenu);
      await tester.pumpAndSettle();
      final menu = find.text('Rename topic');
      expect(menu, findsOneWidget);
      expect(tester.getRect(menu).top, greaterThan(buttonBounds.bottom));
      await tester.tapAt(const Offset(400, 50));
      await tester.pumpAndSettle();

      final prompt = find.text('A wide mountain lake');
      final tile = find.byType(CreationArtworkTile).first;
      final promptBounds = tester.getRect(prompt);
      final tileBounds = tester.getRect(tile);
      final copy = find.byTooltip('Copy prompt');
      final groupActions = find.ancestor(
        of: copy,
        matching: find.byType(CreationHoverActions),
      );
      final fade = find
          .descendant(of: groupActions, matching: find.byType(FadeTransition))
          .first;
      double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
      expect(opacity(), 0);
      expect(copy.hitTestable(), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 5));
      await mouse.moveTo(tileBounds.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      expect(opacity(), allOf(greaterThan(0), lessThan(1)));
      expect(tester.getRect(prompt), promptBounds);
      expect(tester.getRect(tile), tileBounds);
      await tester.pump(const Duration(milliseconds: 180));
      expect(opacity(), 1);
      expect(copy.hitTestable(), findsOneWidget);
      await mouse.moveTo(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(opacity(), 0);
      expect(tester.getRect(tile), tileBounds);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a gallery link reveals the prompt of a tall batch in the middle of a topic',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        laterBatches: 31,
      );
      final repository = media.runner.repository;
      await tester.runAsync(() async {
        final source = media.itemsFor('batch').single;
        for (var i = 0; i < 12; i++) {
          await repository.addItem(
            source.copyWith(
              id: 'portrait-$i',
              batchId: 'later-18',
              ordinal: i,
              width: const Value(9),
              height: const Value(16),
            ),
          );
        }
        await repository.updateBatch(
          'later-18',
          const GenerationBatchRowsCompanion(
            status: Value(GenerationStatus.succeeded),
          ),
        );
        await repository.watchItems().firstWhere((items) => items.length == 13);
      });
      await tester.pump();
      await tester.tap(find.text('All creations').hitTestable().first);
      await tester.pumpAndSettle();
      final artwork = find.byWidgetPredicate(
        (w) => w is CreationArtworkTile && w.item.batchId == 'later-18',
      );
      await tester.tap(artwork.hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More').hitTestable().last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show in topic').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Study 18').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'submitting from the start of a long topic reveals the new batch',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        laterBatches: 120,
      );
      await tester.tap(find.text('Mountain trip'));
      await tester.pumpAndSettle();
      final first = find.text('A wide mountain lake');
      await tester.scrollUntilVisible(
        first,
        -600,
        scrollable: find
            .descendant(
              of: find.byType(CreationTimeline),
              matching: find.byType(Scrollable),
            )
            .first,
        maxScrolls: 150,
      );
      await tester.pumpAndSettle();
      expect(first.hitTestable(), findsOneWidget);
      await tester.runAsync(() async {
        media.updatePrompt('topic', 'Mountain at dusk');
        await media.submit('topic');
        final id = media.lastSubmission('topic')!;
        await media.runner.repository.watchBatches().firstWhere(
          (batches) => batches.any(
            (b) => b.id == id && b.status == GenerationStatus.failed,
          ),
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('Mountain at dusk').hitTestable(), findsOneWidget);
      final row = find.byKey(ValueKey(media.lastSubmission('topic')!)).last;
      expect(
        tester.getRect(row).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byType(CreationComposer)).top + 1,
        ),
      );
    },
  );

  testWidgets(
    'long topics open at the latest batch and gallery links reveal the original batch',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 820);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: true,
        count: 1,
        laterBatches: 30,
      );
      await tester.tap(find.text('Mountain trip'));
      await tester.pumpAndSettle();
      expect(find.text('Study 30').hitTestable(), findsOneWidget);
      expect(find.text('A wide mountain lake').hitTestable(), findsNothing);
      media.addReferencePaths('topic', [media.worksFor('topic').single.path]);
      final composer = find.byType(CreationComposer);
      await tester.enterText(
        find.descendant(of: composer, matching: find.byType(EditableText)),
        List.filled(6, 'a longer draft').join('\n'),
      );
      await tester.pumpAndSettle();
      final latest = find.byKey(const ValueKey('later-30')).first;
      expect(
        tester.getRect(latest).bottom,
        lessThanOrEqualTo(tester.getRect(composer).top),
      );
      await tester.tap(find.text('All creations'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show in topic'));
      await tester.pumpAndSettle();
      expect(find.text('A wide mountain lake').hitTestable(), findsOneWidget);
      expect(find.text('Study 30').hitTestable(), findsNothing);
      final timeline = tester.state(find.byType(CreationTimeline));
      tester.view.physicalSize = const Size(690, 820);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(CreationTimeline)), same(timeline));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'new and saved desktop topic rows align at large text sizes and cover actions fit the thumbnail',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 680);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final media = await _pumpCreationGallery(
        tester,
        desktop: true,
        count: 1,
        locale: const Locale('tr'),
      );
      await tester.runAsync(() => media.setTopicView(CreationTopicView.list));
      await tester.pumpAndSettle();
      final rows = find.byType(CreationTopicListRow);
      expect(rows, findsNWidgets(2));
      final newTitle = AppLocalizations.of(
        tester.element(rows.first),
      )!.creationNewTopic;
      final draftTitle = find.descendant(
        of: rows.first,
        matching: find.text(newTitle),
      );
      final savedTitle = find.descendant(
        of: rows.last,
        matching: find.text('Mountain trip'),
      );
      expect(
        tester.getTopLeft(draftTitle).dx,
        tester.getTopLeft(savedTitle).dx,
      );
      expect(
        tester.getRect(rows.first).bottom,
        lessThan(tester.getRect(rows.last).top),
      );
      await tester.runAsync(() => media.setTopicView(CreationTopicView.covers));
      await tester.pumpAndSettle();
      final card = find.byType(CreationTopicCard);
      final photo = find
          .descendant(of: card, matching: find.byType(CreationFileImage))
          .first;
      final photoSize = tester.getSize(photo);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(1, 1));
      await mouse.moveTo(tester.getCenter(card));
      await tester.pumpAndSettle();
      final more = AppLocalizations.of(
        tester.element(card),
      )!.chatMessageWidgetMoreTooltip;
      final moreButton = find
          .descendant(of: card, matching: find.byTooltip(more))
          .hitTestable();
      expect(tester.getSize(moreButton).width, lessThanOrEqualTo(24));
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tester.getSize(photo), photoSize);
      await mouse.removePointer();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'the creation menu manages preferences before the first mobile topic',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        seedTopic: false,
      );
      await tester.pumpAndSettle();
      final menu = find.byTooltip('Display and waiting games');
      expect(menu.hitTestable(), findsOneWidget);
      Future<void> choose(String label) async {
        await tester.runAsync(() => tester.tap(menu));
        await tester.pumpAndSettle();
        expect(find.text('Change in Settings…'), findsNothing);
        await tester.runAsync(() async {
          await tester.tap(find.text(label));
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
      }

      await choose('Covers only');
      expect(media.topicView, CreationTopicView.covers);
      await choose('Name topics automatically');
      expect(media.autoTitle, isFalse);
      await choose('Off');
      expect(media.waitGame, CreationWaitGame.off);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final desktop in [false, true]) {
    testWidgets(
      'single artwork lightbox returns a reference to its ${desktop ? 'desktop' : 'mobile'} topic draft',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1280, 820)
            : const Size(390, 844);
        if (!desktop) {
          tester.view.padding = const FakeViewPadding(bottom: 34);
          tester.view.viewPadding = const FakeViewPadding(bottom: 34);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.view.resetViewPadding);
        }
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          count: 1,
        );
        await tester.tap(find.text('Mountain trip').first);
        await tester.pumpAndSettle();
        final timeline = tester.getRect(find.byType(CreationTimeline));
        final prompt = tester.getRect(find.text('A wide mountain lake'));
        expect(
          prompt.top - timeline.top,
          lessThan(76),
          reason: 'Short topics start below the header',
        );
        final tile = find.byType(CreationArtworkTile).first;
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('1 / 1'), findsOneWidget);
        final thumbnail = find.bySemanticsLabel('Tab 1 of 1');
        expect(thumbnail, findsOneWidget);
        if (desktop) {
          expect(find.byTooltip('Previous creation'), findsOneWidget);
          expect(find.byTooltip('Next creation'), findsOneWidget);
        } else {
          expect(tester.getTopLeft(thumbnail).dx, 16);
          await tester.tapAt(tester.getCenter(thumbnail) + const Offset(95, 0));
          await tester.pumpAndSettle();
          expect(find.byType(InteractiveViewer), findsNothing);
          await tester.tap(tile);
          await tester.pumpAndSettle();
          await tester.tap(thumbnail);
          await tester.pumpAndSettle();
          expect(find.byType(InteractiveViewer), findsOneWidget);
        }
        await tester.tap(find.byTooltip('More').hitTestable().last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use as reference'));
        await tester.pumpAndSettle();
        expect(find.text('1 / 1'), findsNothing);
        expect(
          tester.getRect(find.text('A wide mountain lake')).top,
          prompt.top,
          reason: 'Adding a reference must not move a short conversation down',
        );
        expect(media.imageReferences('topic'), hasLength(1));
        final path = media.imageReferences('topic').single.path;
        expect(
          media.addReferencePaths('topic', [path]),
          CreationReferenceResult.alreadyAdded,
        );
        expect(media.imageReferences(null), isEmpty);
        final remove = find.byTooltip('Delete');
        if (desktop) {
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
          );
          final ref = find.byKey(ValueKey(path));
          await mouse.addPointer(location: const Offset(0, 0));
          await mouse.moveTo(tester.getCenter(ref));
          await tester.pumpAndSettle();
          final position = tester.getCenter(remove.hitTestable().last);
          await mouse.moveTo(position);
          await mouse.down(position);
          await mouse.up();
          await mouse.removePointer();
        } else {
          await tester.tap(remove.hitTestable().last);
        }
        await tester.pumpAndSettle();
        expect(media.imageReferences('topic'), isEmpty);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'chat image details and the Creation link can be hidden independently',
    (tester) async {
      final media = await _pumpCreationGallery(
        tester,
        desktop: true,
        count: 1,
        chatMessageId: 'chat-result',
      );
      await tester.pumpAndSettle();
      final link = find.text('Show in Creation');
      final info = find.textContaining(_model);
      expect(link, findsOneWidget);
      expect(info, findsOneWidget);
      await tester.runAsync(() => media.settings.setShowChatImageInfo(false));
      await tester.pump();
      expect(info, findsNothing);
      expect(link, findsOneWidget);
      await tester.runAsync(() => media.settings.setShowChatImageLink(false));
      await tester.pump();
      expect(link, findsNothing);
      expect(find.byType(CreationFileImage), findsOneWidget);
      await tester.runAsync(() => media.settings.setShowChatImageInfo(true));
      await tester.pump();
      expect(info, findsOneWidget);
      expect(link, findsNothing);
    },
  );

  testWidgets(
    'creation storage drills from the prompt into a saved artwork preview',
    (tester) async {
      final media = await _pumpCreationGallery(tester, desktop: true, count: 1);
      await tester.pumpAndSettle();
      final file = File(media.itemsFor('batch').single.path);
      final stats = StorageUsageStats(fileCount: 1, bytes: file.lengthSync());
      final host = tester.element(find.byType(DesktopMediaCreationPage));
      Navigator.of(host).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: StorageContentsList(
              category: StorageUsageCategory(
                key: StorageUsageCategoryKey.creations,
                stats: stats,
                subcategories: [
                  StorageUsageSubcategory(
                    id: 'batch',
                    path: file.parent.path,
                    isDirectory: true,
                    stats: stats,
                  ),
                ],
              ),
              fmtBytes: (value) => '$value B',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('storage-content-batch'));
      expect(
        find.descendant(of: row, matching: find.text('A wide mountain lake')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.byType(CreationMediaCover)),
        findsOneWidget,
      );
      await tester.tap(row);
      final item = find.byKey(FileBrowser.itemKey('result.png'));
      for (var i = 0; i < 30 && item.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final more = find.byWidgetPredicate(
        (w) =>
            w is IosIconButton &&
            w.tooltip ==
                AppLocalizations.of(host)!.chatMessageWidgetMoreTooltip,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(more));
      await tester.pumpAndSettle();
      final painted = tester.widget<AnimatedContainer>(
        find.descendant(of: more, matching: find.byType(AnimatedContainer)),
      );
      expect((painted.decoration! as BoxDecoration).shape, BoxShape.circle);
      expect(
        (painted.decoration! as BoxDecoration).color,
        isNot(Colors.transparent),
      );
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('zoomed desktop panning keeps the artwork in the viewer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 820);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await _pumpCreationGallery(tester, desktop: true);
    await tester.tap(find.text('All creations'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CreationArtworkTile).first);
    await tester.pumpAndSettle();
    final stage = find.byType(InteractiveViewer);
    final center = tester.getCenter(stage);
    final controller = tester
        .widget<InteractiveViewer>(stage)
        .transformationController!;
    final dragSource = tester.widget<drag.DraggableWidget>(
      find.descendant(of: stage, matching: find.byType(drag.DraggableWidget)),
    );
    expect(dragSource.isLocationDraggable(center), isTrue);
    controller.value = Matrix4.identity()
      ..translateByDouble(-160, -100, 0, 1)
      ..scaleByDouble(2, 2, 1, 1);
    expect(dragSource.isLocationDraggable(center), isFalse);
    final pan = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 650));
    await pan.moveBy(const Offset(10, 5));
    await tester.pump();
    final before = controller.value.getTranslation();
    await pan.moveBy(const Offset(22, 15));
    await tester.pump();
    final after = controller.value.getTranslation();
    expect(after.x - before.x, closeTo(22, .1));
    expect(after.y - before.y, closeTo(15, .1));
    await pan.up();
    await tester.pumpAndSettle();
    expect(stage, findsOneWidget);
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    expect(stage, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'long mobile artwork prompts leave the actions reachable on a small screen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 480);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final prompt = List.filled(80, 'A wide mountain lake').join('\n');
      await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 1,
        prompt: prompt,
      );
      await tester.tap(find.text('All creations').hitTestable().first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More').hitTestable().last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final heading = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text(prompt),
      );
      final firstAction = find.text('Show in topic').hitTestable();
      expect(firstAction, findsOneWidget);
      final top = tester.getTopLeft(heading);
      await tester.dragFrom(top + const Offset(10, 12), const Offset(0, -90));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(heading).dy, lessThan(top.dy));
      expect(firstAction, findsOneWidget);

      final lastAction = find.text('Delete creation').hitTestable();
      expect(lastAction, findsNothing);
      await tester.drag(find.text('Copy image'), const Offset(0, -160));
      await tester.pumpAndSettle();
      await tester.tap(lastAction);
      await tester.pumpAndSettle();
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'mobile lightbox follows a horizontal swipe and a downward dismissal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await _pumpCreationGallery(tester, desktop: false);
      await tester.tap(find.text('Mountain trip').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      final viewport = find.byType(InteractiveViewer);
      final center = tester.getCenter(viewport);
      final first = await tester.startGesture(center - const Offset(48, 0));
      final second = await tester.startGesture(center + const Offset(48, 0));
      await first.moveBy(const Offset(-36, 0));
      await second.moveBy(const Offset(36, 0));
      await tester.pump();
      expect(
        tester
            .widget<InteractiveViewer>(viewport)
            .transformationController!
            .value
            .getMaxScaleOnAxis(),
        greaterThan(1.2),
      );
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      expect(viewport, findsOneWidget);
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(viewport, findsNothing);
      await tester.tap(find.byType(CreationArtworkTile).first);
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(tester.getCenter(viewport));
      await drag.moveBy(const Offset(-30, 0));
      await tester.pump();
      await drag.moveBy(const Offset(-95, 0));
      await tester.pumpAndSettle();
      final chrome = find.ancestor(
        of: find.text('1 / 2'),
        matching: find.byType(AnimatedOpacity),
      );
      expect(tester.widget<AnimatedOpacity>(chrome.first).opacity, 0);
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.drag(viewport, const Offset(0, 170));
      await tester.pumpAndSettle();
      expect(viewport, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'rapid desktop artwork hover and leaving the conversation retire all controls',
    (tester) async {
      await _pumpCreationGallery(
        tester,
        desktop: true,
        count: 1,
        chatMessageId: 'message',
      );
      await tester.pumpAndSettle();
      final image = find.byType(CreationFileImage).first;
      final inside = tester.getCenter(image);
      final outside = tester.getBottomRight(image) + const Offset(22, 18);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: outside);
      await tester.pump();
      final glass = find.descendant(
        of: find.byType(ChatCreationImages),
        matching: find.byType(BackdropFilter),
      );
      expect(
        tester.widgetList<BackdropFilter>(glass).where((w) => w.enabled),
        isEmpty,
      );
      await mouse.moveTo(inside);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final buttons = tester
          .widgetList<BackdropFilter>(glass)
          .where((w) => w.enabled)
          .toList();
      expect(buttons, hasLength(1));
      await mouse.moveTo(outside);
      await tester.pumpAndSettle();
      expect(
        tester.widgetList<BackdropFilter>(glass).where((w) => w.enabled),
        isEmpty,
      );
      for (var i = 0; i < 6; i++) {
        await mouse.moveTo(inside);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 36));
        await mouse.moveTo(outside);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 10));
      }
      final underGradient = tester.getBottomLeft(image) + const Offset(20, -15);
      await mouse.moveTo(underGradient);
      await tester.pumpAndSettle();
      await mouse.down(underGradient);
      await mouse.up();
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'iOS topic supports canceling and completing an edge swipe with its draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(tester, desktop: false);
      final title = find.text('Mountain trip');
      await tester.tap(title.first);
      await tester.pumpAndSettle();
      final timeline = find.byType(CreationTimeline);
      final route = ModalRoute.of(tester.element(timeline))!;
      expect(route.popGestureEnabled, isTrue);
      media.updatePrompt('topic', 'Keep this draft');
      Future<void> swipe(double distance) async {
        final drag = await tester.startGesture(const Offset(2, 320));
        await drag.moveBy(const Offset(22, 0));
        await tester.pump();
        await drag.moveBy(Offset(distance, 0));
        await tester.pump(const Duration(milliseconds: 160));
        expect(route.popGestureInProgress, isTrue);
        await drag.up();
        await tester.pumpAndSettle();
      }

      await swipe(36);
      expect(timeline, findsOneWidget);
      await swipe(295);
      expect(timeline, findsNothing);
      await tester.tap(title.first);
      await tester.pumpAndSettle();
      expect(find.text('Keep this draft'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('the rewrite panel can be dismissed at its trailing edge', (
    tester,
  ) async {
    var cancelled = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 300,
              child: MediaQuery(
                data: const MediaQueryData(
                  disableAnimations: true,
                  textScaler: TextScaler.linear(1.6),
                ),
                child: CreationEnhancementPanel(
                  desktop: false,
                  original: 'Cup',
                  modelName: 'An unusually long model name',
                  spans: null,
                  onClose: () => cancelled = true,
                  onAgain: () {},
                  onApply: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final bounds = tester.getRect(find.byType(CreationEnhancementPanel));
    final close = tester.getRect(find.byTooltip('Close'));
    expect(close.width, greaterThanOrEqualTo(44));
    await tester.tapAt(Offset(bounds.right - 15, close.center.dy));
    expect(cancelled, isTrue);
    expect(tester.takeException(), isNull);
  });

  for (final desktop in [false, true]) {
    testWidgets(
      'creation model picker edits a custom model without selecting it (desktop=$desktop)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1120, 760)
            : const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: desktop,
          seedTopic: false,
        );
        final current = media.model!;
        const id = 'private-illustrator';
        final provider = _provider.copyWith(
          id: 'custom-media',
          models: [id],
          modelOverrides: {
            id: {'type': 'image'},
          },
        );
        await tester.runAsync(
          () => media.settings.setProviderConfig(provider.id, provider),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(current.spec.displayName).hitTestable());
        await tester.pumpAndSettle();
        final row = find.text(id).hitTestable();
        if (desktop) {
          await tester.tap(
            row,
            kind: PointerDeviceKind.mouse,
            buttons: kSecondaryMouseButton,
          );
        } else {
          await tester.longPress(row);
        }
        await tester.pumpAndSettle();
        expect(find.text('Edit Model'), findsOneWidget);
        final ratio = find.text('1:1').hitTestable();
        await tester.tap(ratio);
        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(
              ValueKey(desktop ? 'model-spec-confirm' : 'model-spec-save'),
            ),
          );
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(row, findsOneWidget);
        expect(media.model!.key, current.key);
        expect(media.model!.capabilities.aspectRatios, contains('1:1'));
        await tester.runAsync(() async {
          await tester.tap(row);
          await media.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(find.text('Image models'), findsNothing);
        expect(media.model!.key, '${provider.id}::$id');
        expect(media.model!.capabilities.aspectRatios, isNot(contains('1:1')));
      },
    );
  }

  testWidgets(
    'mobile model picker uses available height, filters in place and drags closed',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        seedTopic: false,
      );
      await tester.runAsync(() async {
        await media.settings.setProviderConfig(
          _provider.id,
          _provider.copyWith(
            models: [_model, for (var i = 0; i < 80; i++) 'gpt-image-test-$i'],
          ),
        );
      });
      await tester.pumpAndSettle();
      final current = media.model!.spec.displayName;
      await tester.tap(find.text(current).hitTestable().last);
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      final list = find.descendant(of: sheet, matching: find.byType(ListView));
      final title = find.text('Image models');
      expect(tester.getSize(list).height, greaterThan(450));
      expect(find.text('gpt-image-test-79'), findsNothing);
      final titleTop = tester.getTopLeft(title).dy;
      await tester.drag(list, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(title.hitTestable(), findsOneWidget);
      final search = find.descendant(
        of: sheet,
        matching: find.byType(EditableText),
      );
      await tester.enterText(search, 'gpt-image-test-79');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title).dy, closeTo(titleTop, 1));
      tester.view.viewInsets = const FakeViewPadding(bottom: 305);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(search.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(list).dy, lessThanOrEqualTo(844 - 305));
      await tester.runAsync(() async {
        await tester.tap(find.text('gpt-image-test-79').hitTestable().last);
        await media.preferences.flushPendingWrites();
      });
      await tester.pumpAndSettle();
      expect(media.model!.spec.id, 'gpt-image-test-79');
      expect(sheet, findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(find.text('gpt-image-test-79').hitTestable().last);
      await tester.pumpAndSettle();
      final start = Offset(
        tester.getCenter(title).dx,
        tester.getTopLeft(title).dy - 12,
      );
      final drag = await tester.startGesture(start);
      await drag.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 100));
      await drag.moveBy(const Offset(0, 24));
      await tester.pump();
      expect(tester.getTopLeft(title).dy, greaterThan(titleTop));
      await drag.up();
      await tester.pumpAndSettle();
      expect(title.hitTestable(), findsOneWidget);
      await tester.flingFrom(start, const Offset(0, 500), 1400);
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(media.model!.spec.id, 'gpt-image-test-79');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('search and the dismiss handle survive a landscape keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(660, 410);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);
    final media = await _pumpCreationGallery(
      tester,
      desktop: false,
      seedTopic: false,
    );
    await tester.runAsync(
      () => media.settings.setProviderConfig(
        _provider.id,
        _provider.copyWith(
          models: [_model, for (var i = 0; i < 15; i++) 'gpt-image-test-$i'],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(media.model!.spec.displayName).hitTestable().last,
    );
    await tester.pumpAndSettle();
    final sheet = find.byType(BottomSheet);
    final search = find.descendant(
      of: sheet,
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, 'test-1');
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 210);
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(search);
    expect(field.controller.text, 'test-1');
    expect(field.focusNode.hasFocus, isTrue);
    tester.view.physicalSize = const Size(667, 320);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    final title = find.text('Image models');
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    expect(title.hitTestable(at: const Alignment(0, -.9)), findsOneWidget);
    expect(title.hitTestable(at: const Alignment(0, .9)), findsOneWidget);
    final grip = tester.getRect(sheet).topCenter + const Offset(0, 12);
    await tester.flingFrom(grip, const Offset(0, 180), 1400);
    await tester.pumpAndSettle();
    expect(sheet, findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (surface, chat, saved) in [
    ('creation', false, 0),
    ('chat', true, 0),
    ('chat with saved layers', true, 2),
  ]) {
    testWidgets(
      '$surface shows the receive timeout and billing warning before retry',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 720);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: false,
          count: saved,
          chatMessageId: chat ? 'message' : null,
        );
        final status = saved > 0
            ? GenerationStatus.partial
            : GenerationStatus.failed;
        final repo = media.runner.repository;
        await tester.runAsync(() async {
          await repo.updateBatch(
            'batch',
            GenerationBatchRowsCompanion(
              status: Value(status),
              errorJson: const Value(
                '{"kind":"receiveTimeout","timeoutMinutes":10,"automaticRetry":false}',
              ),
            ),
          );
          await repo.watchBatches().firstWhere(
            (rows) => rows.single.status == status,
          );
        });
        await tester.pumpAndSettle();
        if (!chat) {
          await tester.tap(find.text('Mountain trip'));
          await tester.pumpAndSettle();
        }
        expect(find.textContaining('Response timed out'), findsOneWidget);
        final hint = find.textContaining('duplicate charges');
        expect(tester.widget<Text>(hint).data, contains('10 minutes'));
        expect(
          tester.renderObject<RenderParagraph>(hint).didExceedMaxLines,
          isFalse,
        );
        if (saved > 0) {
          expect(find.byType(CreationFileImage), findsWidgets);
          expect(find.text('Generate again').hitTestable(), findsOneWidget);
        } else {
          expect(find.text('Try again'), findsOneWidget);
          await tester.ensureVisible(find.text('Request details'));
          await tester.tap(find.text('Request details'));
          await tester.pumpAndSettle();
          expect(find.text('Manual retry'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final status in [GenerationStatus.failed, GenerationStatus.succeeded]) {
    testWidgets(
      'short topic stays at the top after a tall placeholder becomes ${status.name}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 640);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final media = await _pumpCreationGallery(
          tester,
          desktop: false,
          count: 0,
        );
        await tester.pumpAndSettle();
        final repo = media.runner.repository;
        await tester.runAsync(() async {
          await repo.updateBatch(
            'batch',
            const GenerationBatchRowsCompanion(
              status: Value(GenerationStatus.running),
              paramsJson: Value('{"aspectRatio":"9:16","count":1}'),
            ),
          );
          await repo.watchBatches().firstWhere(
            (rows) => rows.single.status.isActive,
          );
        });
        await tester.pump();
        await tester.tap(find.text('Mountain trip'));
        for (var frame = 0; frame < 6; frame++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(CreationTimeline), findsOneWidget);
        await tester.runAsync(() async {
          if (status == GenerationStatus.succeeded) {
            final folder = await Directory.systemTemp.createTemp(
              'creation-layout',
            );
            addTearDown(() => folder.delete(recursive: true));
            final file = await File(
              '${folder.path}/result.png',
            ).writeAsBytes(image.encodePng(image.Image(width: 16, height: 9)));
            await repo.addItem(
              GenerationItemRow(
                id: 'image',
                batchId: 'batch',
                ordinal: 0,
                mode: MediaMode.image,
                path: file.path,
                mime: 'image/png',
                width: 16,
                height: 9,
                byteSize: await file.length(),
                favorite: false,
                status: GenerationItemStatus.ready,
                createdAt: DateTime.now(),
              ),
            );
          }
          await repo.updateBatch(
            'batch',
            GenerationBatchRowsCompanion(
              status: Value(status),
              errorJson: Value(
                status == GenerationStatus.failed
                    ? '{"kind":"invalidResponse","statusCode":402,"message":"HTTP 402"}'
                    : null,
              ),
            ),
          );
          await repo.watchBatches().firstWhere(
            (rows) => rows.single.status == status,
          );
        });
        for (var frame = 0; frame < 6; frame++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        final top = tester.getTopLeft(find.byType(CreationTimeline)).dy;
        final first = tester
            .getTopLeft(find.byKey(const ValueKey('batch')).last)
            .dy;
        expect(first - top, closeTo(12, 1));
        if (status == GenerationStatus.failed) {
          expect(find.textContaining('Payment required'), findsOneWidget);
          expect(find.textContaining('spending limit'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'collapsing the prompt after a job finishes realigns a short topic',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final media = await _pumpCreationGallery(
        tester,
        desktop: false,
        count: 0,
      );
      final repo = media.runner.repository;
      final prompt = List.generate(40, (i) => 'Mountain study $i').join('\n');
      await tester.runAsync(() async {
        await repo.updateBatch(
          'batch',
          GenerationBatchRowsCompanion(
            status: const Value(GenerationStatus.running),
            prompt: Value(prompt),
            paramsJson: const Value('{"aspectRatio":"9:16","count":4}'),
          ),
        );
        await repo.watchBatches().firstWhere(
          (rows) => rows.single.status.isActive,
        );
      });
      await tester.tap(find.text('Mountain trip'));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final text = find.text(prompt);
      await tester.ensureVisible(text);
      await tester.pump();
      await tester.tap(text);
      await tester.pump();
      expect(tester.widget<Text>(text).maxLines, isNull);
      await tester.runAsync(() async {
        await repo.updateBatch(
          'batch',
          const GenerationBatchRowsCompanion(
            status: Value(GenerationStatus.failed),
          ),
        );
        await repo.watchBatches().firstWhere(
          (rows) => rows.single.status == GenerationStatus.failed,
        );
      });
      await tester.pumpAndSettle();
      await tester.ensureVisible(text);
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(CreationTimeline));
      final visiblePrompt = tester.getRect(text).intersect(viewport);
      await tester.tapAt(visiblePrompt.topLeft + const Offset(12, 12));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(text).maxLines, 2);
      final row = find.byKey(const ValueKey('batch')).last;
      expect(tester.getTopLeft(row).dy - viewport.top, closeTo(12, 1));
    },
  );

  for (final chat in [false, true]) {
    testWidgets(
      '${chat ? 'chat' : 'creation timeline'} preserves a playing card through result publication',
      (tester) async {
        final visibility = VisibilityDetectorController.instance;
        final previousInterval = visibility.updateInterval;
        visibility.updateInterval = Duration.zero;
        addTearDown(() => visibility.updateInterval = previousInterval);
        final (
          harness,
          settings,
          runner,
          controller,
          folder,
        ) = (await tester.runAsync(() async {
          final harness = await BusinessTestHarness.create();
          final settings = SettingsProvider(harness.preferences);
          await settings.loaded;
          await settings.setProviderConfig(_provider.id, _provider);
          final repository = MediaRepository(harness.database);
          final runner = MediaGenerationRunner(
            repository: repository,
            files: const MediaFileStore(),
          );
          await runner.initialized;
          final folder = await Directory.systemTemp.createTemp(
            'creation-reveal',
          );
          await File(
            '${folder.path}/result.png',
          ).writeAsBytes(image.encodePng(image.Image(width: 12, height: 12)));
          final created = DateTime(2026, 4);
          await repository.enqueue(
            GenerationBatchRowsCompanion.insert(
              id: 'playing-batch',
              topicId: chat ? const Value.absent() : const Value('topic'),
              messageId: chat ? const Value('message') : const Value.absent(),
              providerId: _provider.id,
              modelId: _model,
              mode: MediaMode.image,
              prompt: 'Bird in a garden',
              paramsJson: jsonEncode({
                'count': chat ? 1 : 3,
                if (chat)
                  GenerateImageTool.callIdParameter: 'active-generation',
              }),
              referencesJson: '[]',
              status: GenerationStatus.running,
              source: chat ? GenerationSource.chat : GenerationSource.workbench,
              createdAt: created,
            ),
            topic: chat
                ? null
                : GenerationTopicRowsCompanion.insert(
                    id: 'topic',
                    title: 'Garden',
                    titleSource: GenerationTitleSource.manual,
                    createdAt: created,
                    updatedAt: created,
                  ),
          );
          if (!chat) {
            await repository.addItem(
              GenerationItemRow(
                id: 'previous-result',
                batchId: 'playing-batch',
                ordinal: 1,
                mode: MediaMode.image,
                path: '${folder.path}/result.png',
                mime: 'image/png',
                byteSize: 1,
                favorite: false,
                status: GenerationItemStatus.ready,
                createdAt: created,
              ),
            );
          }
          final controller = MediaCreationController(
            runner: runner,
            settings: settings,
            preferences: harness.preferences,
          );
          await repository.watchBatches().first;
          await repository.watchItems().first;
          return (harness, settings, runner, controller, folder);
        }))!;
        addTearDown(() async {
          controller.dispose();
          settings.dispose();
          await runner.shutdown();
          runner.dispose();
          await harness.close();
          await folder.delete(recursive: true);
        });
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<MediaCreationController>.value(
                value: controller,
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: child!,
              ),
              home: Scaffold(
                body: chat
                    ? const ChatCreationImages(
                        messageId: 'message',
                        attachments: [],
                        streaming: true,
                      )
                    : const CreationTimeline(topicId: 'topic', desktop: true),
              ),
            ),
          ),
        );
        await tester.pump();
        final waiting = find.byWidgetPredicate(
          (widget) => widget is CreationWaitingCard && widget.result == null,
        );
        expect(waiting, findsNWidgets(chat ? 1 : 2));
        if (chat) {
          final projection = projectAssistantTimeline(
            parts: const [
              ToolCallPart(
                '{"id":"active-generation","name":"generate_image","arguments":{}}',
              ),
            ],
            liveTools: const [],
            reasoningSegments: const [],
            visualContent: '',
            partsArrivalOrdered: true,
          );
          final placement = ChatImagePlacement.resolve(
            tester.element(waiting.first),
            'message',
            const [],
            projection,
            listen: false,
          )!;
          expect(
            placement.atCall.values.single.single.batch!.id,
            'playing-batch',
          );
          expect(placement.footer, isEmpty);
        }
        await tester.tap(waiting.first);
        await tester.pump();
        expect(find.bySemanticsLabel('Score 0'), findsOneWidget);
        await tester.runAsync(() async {
          for (var ordinal = 0; ordinal < (chat ? 1 : 2); ordinal++) {
            await runner.repository.addItem(
              GenerationItemRow(
                id: 'result-$ordinal',
                batchId: 'playing-batch',
                ordinal: chat ? ordinal : ordinal + 2,
                mode: MediaMode.image,
                path: '${folder.path}/result.png',
                mime: 'image/png',
                byteSize: 1,
                favorite: false,
                status: GenerationItemStatus.ready,
                createdAt: DateTime(2026, 4),
              ),
            );
          }
          await runner.repository.updateBatch(
            'playing-batch',
            const GenerationBatchRowsCompanion(
              status: Value(GenerationStatus.succeeded),
            ),
          );
          await runner.repository.watchBatches().first;
          await runner.repository.watchItems().first;
        });
        await tester.pump();
        expect(find.text('Creation ready · 0'), findsOneWidget);
        if (chat) {
          expect(find.text('Image created'), findsOneWidget);
        }
        final images = find.byType(
          chat ? CreationFileImage : CreationArtworkTile,
        );
        expect(images, chat ? findsNothing : findsNWidgets(2));
        await tester.pump(const Duration(milliseconds: 1500));
        expect(find.text('Creation ready · 0'), findsNothing);
        if (chat) {
          expect(find.text('Image created'), findsNothing);
        }
        expect(images, findsNWidgets(chat ? 1 : 3));
        if (chat) {
          final events = <ChatNavigationAction>[];
          final subscription = ChatActionBus.instance.navigationStream.listen(
            events.add,
          );
          addTearDown(subscription.cancel);
          final path = tester.widget<CreationFileImage>(images.first).path;
          await tester.tap(images.first);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('More').hitTestable().last);
          await tester.pumpAndSettle();
          expect(find.text('Reuse inputs'), findsNothing);
          await tester.tap(find.text('Use as reference'));
          await tester.pumpAndSettle();
          expect(
            events.whereType<PrefillChatImage>().single.path,
            SandboxPathResolver.resolveForIo(path),
          );
          expect(controller.imageReferences(null), isEmpty);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final desktop in [false, true]) {
    testWidgets(
      'creation composer exposes supported image controls on ${desktop ? 'desktop' : 'mobile'}',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1280, 820)
            : const Size(390, 844);
        if (!desktop) {
          tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
          tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
          addTearDown(tester.view.resetPadding);
          addTearDown(tester.view.resetViewPadding);
        }
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final (harness, settings, runner, controller) = (await tester.runAsync(
          () async {
            final harness = await BusinessTestHarness.create();
            final settings = SettingsProvider(harness.preferences);
            await settings.loaded;
            await settings.setProviderConfig(_provider.id, _provider);
            await settings.setProviderConfig(_videoProvider.id, _videoProvider);
            final runner = MediaGenerationRunner(
              repository: MediaRepository(harness.database),
              files: const MediaFileStore(),
            );
            await runner.initialized;
            final controller = MediaCreationController(
              runner: runner,
              settings: settings,
              preferences: harness.preferences,
            );
            return (harness, settings, runner, controller);
          },
        ))!;
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<SettingsProvider>.value(value: settings),
              ChangeNotifierProvider<MediaCreationController>.value(
                value: controller,
              ),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: desktop
                  ? const DesktopMediaCreationPage()
                  : MediaCreationPage(onOpenDrawer: () {}),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(CreationComposer), findsOneWidget);
        expect(find.byTooltip('Generate'), findsOneWidget);
        expect(find.byTooltip('Add reference image'), findsOneWidget);
        final composer = find.byType(CreationComposer);
        final input = find.descendant(
          of: composer,
          matching: find.byType(EditableText),
        );
        final send = find.byTooltip('Generate');
        expect(
          tester.getCenter(input).dy,
          closeTo(tester.getCenter(send).dy, 1),
        );
        controller.addReferencePaths(null, ['/sample/reference.png']);
        await tester.pump();
        final thumb = find.descendant(
          of: composer,
          matching: find.byType(CreationFileImage),
        );
        expect(
          tester.getTopLeft(thumb).dx - tester.getTopLeft(composer).dx,
          closeTo(14, 1),
        );
        controller.setReferences(null, []);
        await tester.pump();
        expect(
          find.text(desktop ? '1 image' : 'Auto · 1 image'),
          findsOneWidget,
        );
        final modelAvatars = find.byWidgetPredicate(
          (w) =>
              w is ConfigurableAvatar &&
              w.fallbackAsset == 'assets/icons/openai.svg' &&
              w.name == _model,
        );
        expect(
          find.descendant(of: composer, matching: modelAvatars),
          findsOneWidget,
        );
        await tester.tap(find.text(_model).hitTestable().last);
        await tester.pumpAndSettle();
        expect(modelAvatars, findsNWidgets(2));
        for (final avatar in tester.widgetList<ConfigurableAvatar>(
          modelAvatars,
        )) {
          expect(avatar.withBackground, isFalse);
        }
        final menuIcon = modelAvatars.hitTestable().last;
        final menuText = find.text(_model).hitTestable().last;
        final labelColumn = find
            .ancestor(of: menuText, matching: find.byType(Column))
            .first;
        expect(
          tester.getCenter(menuIcon).dy,
          closeTo(tester.getCenter(labelColumn).dy, 1),
        );
        final search = find.byType(CreationSearchBox).hitTestable().last;
        expect(
          tester.getTopLeft(find.text('Test Images')).dy -
              tester.getBottomLeft(search).dy,
          inInclusiveRange(6.0, 20.0),
        );
        await tester.tapAt(const Offset(1, 1));
        await tester.pumpAndSettle();

        await tester.tap(find.text(desktop ? '1 image' : 'Auto · 1 image'));
        await tester.pumpAndSettle();
        final custom = find.text('Custom').hitTestable();
        expect(
          tester.renderObject<RenderParagraph>(custom).didExceedMaxLines,
          isFalse,
        );
        await tester.tap(custom);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(find.byTooltip('Increase Image count'));
          await harness.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(controller.count, 2);
        await tester.runAsync(() async {
          await tester.tap(find.byTooltip('Decrease Image count'));
          await harness.preferences.flushPendingWrites();
        });
        await tester.pumpAndSettle();
        expect(controller.count, 1);
        await tester.tapAt(const Offset(1, 1));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(desktop ? 'More options' : 'Auto · 1 image'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Extra parameters (JSON)'), findsOneWidget);
        expect(find.text('Quality'), findsOneWidget);
        expect(find.text('Background'), findsOneWidget);
        expect(find.text('Negative prompt'), findsNothing);
        await tester.tapAt(const Offset(1, 1));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          controller.setMode(MediaMode.video);
          controller.selectDuration(8);
          controller.selectResolution('720p');
          controller.showFrames(null, true);
          await harness.preferences.flushPendingWrites();
        });
        await tester.pump();
        expect(
          find.text(desktop ? '8 seconds' : 'Auto · 8 seconds'),
          findsOneWidget,
        );
        expect(find.text('First frame'), findsOneWidget);
        expect(find.text('Last frame'), findsOneWidget);
        expect(controller.canSubmit(null), isFalse);
        await tester.runAsync(() async {
          controller.selectResolution('1080p');
          controller.setFrame(null, MediaReferenceRole.lastFrame, '/last.png');
          await harness.preferences.flushPendingWrites();
        });
        expect(controller.resolutionFor(null), '720p');
        expect(controller.canSubmit(null), isFalse);
        controller.setFrame(null, MediaReferenceRole.firstFrame, '/first.png');
        await tester.pump();
        expect(controller.canSubmit(null), isTrue);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          controller.dispose();
          settings.dispose();
          await runner.shutdown();
          runner.dispose();
          await harness.close();
        });
      },
    );
  }
}

Future<MediaCreationController> _pumpCreationGallery(
  WidgetTester tester, {
  required bool desktop,
  Map<String, Object?> initial = const {},
  int count = 2,
  MediaMode batchMode = MediaMode.image,
  String prompt = 'A wide mountain lake',
  Map<String, Object?> batchParameters = const {},
  Locale locale = const Locale('en'),
  bool seedTopic = true,
  String? chatMessageId,
  List<ImagePart> chatAttachments = const [],
  int laterBatches = 0,
  bool portraitTiles = false,
  bool withReferences = false,
  bool withNotifications = false,
}) async {
  final (harness, settings, runner, controller, folder) = (await tester
      .runAsync(() async {
        final harness = await BusinessTestHarness.create(initial: initial);
        final settings = SettingsProvider(harness.preferences);
        await settings.loaded;
        await settings.setProviderConfig(_provider.id, _provider);
        final repository = MediaRepository(harness.database);
        final folder = await Directory.systemTemp.createTemp(
          'creation-gallery-test',
        );
        final runner = MediaGenerationRunner(
          repository: repository,
          files: MediaFileStore(
            directory: () async => Directory('${folder.path}/generations'),
          ),
          clientFactory: (_, _) => MockClient(
            (_) async =>
                http.Response('{"error":{"message":"Fixture response"}}', 400),
          ),
        );
        await runner.initialized;
        if (seedTopic) {
          final (width, height) = portraitTiles ? (720, 1280) : (30, 17);
          Future<File> png(String name, int width, int height) =>
              File('${folder.path}/$name.png').writeAsBytes(
                image.encodePng(image.Image(width: width, height: height)),
              );
          final file = await png('result', width, height);
          final thumbnail = portraitTiles ? await png('thumb', 288, 512) : null;
          final refs = <MediaReference>[];
          if (withReferences) {
            final dir = await Directory(
              '${folder.path}/generations/batch/refs',
            ).create(recursive: true);
            for (var i = 0; i < 2; i++) {
              await file.copy('${dir.path}/$i.png');
              refs.add(
                MediaReference('kelivo-file:///generations/batch/refs/$i.png'),
              );
            }
            refs.add(
              const MediaReference(
                'kelivo-file:///generations/batch/refs/removed.png',
                unavailable: true,
              ),
            );
          }
          final created = DateTime(2025, 1, 2);
          await repository.enqueue(
            GenerationBatchRowsCompanion.insert(
              id: 'batch',
              topicId: chatMessageId == null
                  ? const Value('topic')
                  : const Value.absent(),
              messageId: Value(chatMessageId),
              providerId: _provider.id,
              modelId: _model,
              mode: batchMode,
              prompt: prompt,
              paramsJson: jsonEncode(batchParameters),
              referencesJson: jsonEncode([for (final r in refs) r.toJson()]),
              status: GenerationStatus.succeeded,
              source: chatMessageId == null
                  ? GenerationSource.workbench
                  : GenerationSource.chat,
              createdAt: created,
            ),
            topic: GenerationTopicRowsCompanion.insert(
              id: 'topic',
              title: 'Mountain trip',
              titleSource: GenerationTitleSource.manual,
              createdAt: created,
              updatedAt: created,
            ),
          );
          for (var index = 0; index < count; index++) {
            await harness.database
                .into(harness.database.generationItemRows)
                .insert(
                  GenerationItemRowsCompanion.insert(
                    id: 'image-$index',
                    batchId: 'batch',
                    ordinal: index,
                    mode: MediaMode.image,
                    width: Value(width),
                    height: Value(height),
                    thumbnailPath: Value(thumbnail?.path),
                    path: file.path,
                    mime: 'image/png',
                    byteSize: await file.length(),
                    status: GenerationItemStatus.ready,
                    createdAt: created,
                  ),
                );
          }
          for (var i = 1; i <= laterBatches; i++) {
            await repository.enqueue(
              GenerationBatchRowsCompanion.insert(
                id: 'later-$i',
                topicId: const Value('topic'),
                providerId: _provider.id,
                modelId: _model,
                mode: MediaMode.image,
                prompt: 'Study $i',
                paramsJson: '{}',
                referencesJson: '[]',
                status: GenerationStatus.cancelled,
                source: GenerationSource.workbench,
                createdAt: created.add(Duration(minutes: i)),
              ),
            );
          }
        }
        final controller = MediaCreationController(
          runner: runner,
          settings: settings,
          preferences: harness.preferences,
        );
        await repository.watchItems().first;
        return (harness, settings, runner, controller, folder);
      }))!;
  if (withReferences) {
    final previous = SandboxPathResolver.docsDir;
    final support = SandboxPathResolver.supportDir;
    SandboxPathResolver.debugSetDirs(docsDir: folder.path);
    addTearDown(
      () => SandboxPathResolver.debugSetDirs(
        docsDir: previous,
        supportDir: support,
      ),
    );
  }
  addTearDown(() async {
    controller.dispose();
    settings.dispose();
    await runner.shutdown();
    runner.dispose();
    await harness.close();
    await folder.delete(recursive: true);
  });
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<MediaCreationController>.value(
          value: controller,
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: withNotifications
            ? (_, child) => AppSnackBarOverlay(child: child!)
            : null,
        home: chatMessageId != null
            ? Scaffold(
                body: ChatCreationImages(
                  messageId: chatMessageId,
                  attachments: chatAttachments,
                  streaming: false,
                ),
              )
            : desktop
            ? const DesktopMediaCreationPage()
            : MediaCreationPage(onOpenDrawer: () {}),
      ),
    ),
  );
  return controller;
}
