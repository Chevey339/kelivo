import "../../../support/business_test_harness.dart";
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/features/model/widgets/model_select_sheet.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/model_tag_wrap.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/theme/theme_factory.dart';

ProviderConfig _providerConfig(String key, String name, List<String> models) {
  return ProviderConfig(
    id: key,
    enabled: true,
    name: name,
    apiKey: '',
    baseUrl: '',
    providerType: ProviderKind.openai,
    models: models,
  );
}

Future<SettingsProvider> _settingsWithProviders(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();

  final providerKeys = <String>[];
  for (var i = 0; i < 10; i++) {
    final key = 'provider-$i';
    providerKeys.add(key);
    final models = [
      for (var model = 0; model < 4; model++)
        '$key-model-${model.toString().padLeft(2, '0')}',
    ];
    await settings.setProviderConfig(
      key,
      _providerConfig(key, 'Provider $i Long Name', models),
    );
  }
  await settings.setProvidersOrder(providerKeys);
  await settings.setCurrentModel('provider-0', 'provider-0-model-00');
  return settings;
}

Future<SettingsProvider> _settingsWithOnlyTestProviders(
  WidgetTester tester,
) async {
  final settings = await _settingsWithProviders(tester);
  for (final key in settings.providerConfigs.keys.toList()) {
    if (!key.startsWith('provider-')) {
      await settings.removeProviderConfig(key);
    }
  }
  return settings;
}

Future<SettingsProvider> _settingsWithLongSingleProvider(
  WidgetTester tester,
) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();

  const key = 'provider-long';
  final models = [
    for (var model = 0; model < 20; model++)
      '$key-model-${model.toString().padLeft(2, '0')}',
  ];
  await settings.setProviderConfig(
    key,
    _providerConfig(key, 'Provider Long Name', models),
  );
  await settings.setProvidersOrder(const [key]);
  await settings.setCurrentModel(key, '$key-model-19');
  return settings;
}

Future<void> _pumpModelSelector(
  WidgetTester tester, {
  required SettingsProvider settings,
  ThemeData? theme,
  String? limitProviderKey,
  bool includeEmbedding = false,
  String? initialProviderKey,
  String? initialModelId,
  CreationModelSlot? creationSlot,
  TextScaler textScaler = TextScaler.noScaling,
  ValueChanged<ModelSelection?>? onSelected,
  NotificationListenerCallback<ScrollUpdateNotification>? onScrollUpdate,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<AssistantProvider>(
          create: (_) =>
              AssistantProvider(preferences: createBusinessTestPreferences()),
        ),
      ],
      child: MaterialApp(
        theme: theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: onScrollUpdate,
            child: child!,
          ),
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                key: const ValueKey('open-model-selector'),
                onPressed: () async {
                  final selection = await showModelSelector(
                    context,
                    limitProviderKey: limitProviderKey,
                    creationSlot: creationSlot,
                    includeEmbedding: includeEmbedding,
                    initialProviderKey: initialProviderKey,
                    initialModelId: initialModelId,
                  );
                  onSelected?.call(selection);
                },
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.byKey(const ValueKey('open-model-selector')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });
  await tester.pump(const Duration(milliseconds: 500));
}

bool _providerTabSelected(WidgetTester tester, String providerKey) {
  final semantics = tester.widget<Semantics>(
    find.descendant(
      of: find.byKey(ValueKey('model-selector-provider-tab-$providerKey')),
      matching: find.byType(Semantics),
    ),
  );
  return semantics.properties.selected ?? false;
}

bool _hasInvisibleAncestor(WidgetTester tester, Finder finder) {
  final element = tester.element(finder);
  var hidden = false;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is Visibility && !widget.visible) hidden = true;
    if (widget is Offstage && widget.offstage) hidden = true;
    if (widget is Opacity && widget.opacity == 0) hidden = true;
    return !hidden;
  });
  return hidden;
}

/// Fill of a painted surface inside the sheet, whichever widget paints it.
Color _surfaceColor(WidgetTester tester, String key) {
  final widget = tester.widget(find.byKey(ValueKey(key)));
  if (widget is Container) {
    final decoration = widget.decoration;
    return decoration is BoxDecoration ? decoration.color! : widget.color!;
  }
  if (widget is DecoratedBox) {
    return (widget.decoration as BoxDecoration).color!;
  }
  if (widget is ColoredBox) return widget.color;
  throw StateError('$key does not paint a surface');
}

Future<void> _dismissModelSelector(WidgetTester tester) async {
  final bottomSheet = find.byType(BottomSheet);
  if (bottomSheet.evaluate().isEmpty) return;
  Navigator.of(tester.element(bottomSheet)).pop();
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'dragging the model sheet header expands above its opening height',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();
      final header = find.byKey(const ValueKey('model-selector-header'));
      final top = tester.getTopLeft(header).dy;
      await tester.dragFrom(
        Offset(tester.getCenter(header).dx, top + 12),
        const Offset(0, -130),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(header).dy, lessThan(top - 50));
      Navigator.of(tester.element(header)).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'the model sheet can be dragged closed above a landscape keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(844, 390);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetViewInsets);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 174);
      await tester.pumpAndSettle();
      final header = find.byKey(const ValueKey('model-selector-header'));
      final list = find.byKey(const ValueKey('model-selector-list'));
      final grip = tester.getRect(header).topCenter + const Offset(0, 12);
      final drag = await tester.startGesture(grip);
      await drag.moveBy(const Offset(0, 22));
      await tester.pump();
      await drag.moveBy(const Offset(0, 55));
      await tester.pump();
      expect(tester.getSize(list).height, greaterThan(40));
      expect(tester.takeException(), isNull);
      await drag.moveBy(const Offset(0, 220));
      await drag.up();
      await tester.pumpAndSettle();
      expect(header, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets(
      'image model picker keeps favorites inside its model type on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.physicalSize = platform == TargetPlatform.iOS
              ? const Size(390, 844)
              : const Size(1100, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final settings = await _settingsWithOnlyTestProviders(tester);
          addTearDown(settings.dispose);
          await settings.setProviderConfig(
            'provider-0',
            _providerConfig('provider-0', 'Provider', [
              'gpt-5',
              'gpt-image-2',
            ]).copyWith(
              baseUrl: 'https://example.test/v1',
              modelOverrides: {
                'gpt-5': {'name': 'Pinned chat model'},
                'gpt-image-2': {'name': 'Pinned image model'},
              },
            ),
          );
          await settings.togglePinModel('provider-0', 'gpt-5');
          await settings.togglePinModel('provider-0', 'gpt-image-2');
          ModelSelection? selection;
          await _pumpModelSelector(
            tester,
            settings: settings,
            creationSlot: CreationModelSlot.image,
            onSelected: (value) => selection = value,
          );
          expect(find.text('Pinned chat model'), findsNothing);
          expect(find.text('Pinned image model'), findsOneWidget);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pinned image model'));
          await tester.pumpAndSettle();
          expect(selection?.modelId, 'gpt-image-2');
          await tester.pumpWidget(const SizedBox());
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
    testWidgets(
      'model picker uses custom icons for logical aliases on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          tester.view.physicalSize = platform == TargetPlatform.iOS
              ? const Size(390, 844)
              : const Size(1100, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final settings = await _settingsWithOnlyTestProviders(tester);
          addTearDown(settings.dispose);
          await settings.setProviderConfig(
            'provider-0',
            _providerConfig('provider-0', 'Provider', ['alias']).copyWith(
              modelOverrides: {
                'alias': {
                  'apiModelId': 'gpt-4o',
                  'name': 'Custom model',
                  'avatar': {'type': 'emoji', 'value': '🌟'},
                },
              },
            ),
          );
          await _pumpModelSelector(
            tester,
            settings: settings,
            limitProviderKey: 'provider-0',
          );
          expect(find.text('Custom model'), findsOneWidget);
          expect(find.text('🌟'), findsOneWidget);
          Navigator.of(tester.element(find.text('Custom model'))).pop();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  for (final (platform, limited) in [
    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS])
      for (final limited in [false, true]) (platform, limited),
  ]) {
    testWidgets(
      'model picker excludes disabled models and pinned entries on $platform limited=$limited',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = platform == TargetPlatform.iOS
            ? const Size(390, 844)
            : const Size(1100, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        try {
          final settings = await _settingsWithOnlyTestProviders(tester);
          addTearDown(settings.dispose);
          for (final key in settings.providerConfigs.keys) {
            await settings.removeProviderConfig(key);
          }
          await settings.setProviderConfig(
            'oauth',
            ProviderConfig(
              id: 'oauth',
              enabled: true,
              name: 'OAuth account',
              apiKey: '',
              baseUrl: OAuthProvider.chatgpt.baseUrl,
              oauthProvider: OAuthProvider.chatgpt,
              models: [
                'enabled-model',
                'disabled-model',
                'gpt-image-2',
                'sora-2',
                'gemini-2.5-flash-image',
              ],
              disabledModels: {'disabled-model'},
              modelOverrides: {
                'gpt-image-2': {'name': 'Standalone image'},
                'sora-2': {'name': 'Standalone video'},
                'gemini-2.5-flash-image': {'name': 'Gemini chat image'},
              },
            ),
          );
          // Old/imported favorites must not bypass the disabled-model filter.
          await settings.togglePinModel('oauth', 'disabled-model');
          await settings.togglePinModel('oauth', 'gpt-image-2');
          await settings.togglePinModel('oauth', 'sora-2');
          await settings.setCurrentModel('oauth', 'enabled-model');
          await _pumpModelSelector(
            tester,
            settings: settings,
            limitProviderKey: limited ? 'oauth' : null,
          );
          await tester.pumpAndSettle();
          expect(find.text('enabled-model'), findsOneWidget);
          expect(find.text('Gemini chat image'), findsOneWidget);
          expect(find.text('Standalone image'), findsNothing);
          expect(find.text('Standalone video'), findsNothing);
          expect(
            find.textContaining('disabled-model', findRichText: true),
            findsNothing,
          );
          Navigator.of(tester.element(find.text('enabled-model'))).pop();
          await tester.pumpAndSettle();
          await settings.setModelEnabled('oauth', 'enabled-model', false);
          await _pumpModelSelector(
            tester,
            settings: settings,
            limitProviderKey: limited ? 'oauth' : null,
          );
          await tester.pumpAndSettle();
          expect(find.text('enabled-model'), findsNothing);
          expect(
            find.textContaining('disabled-model', findRichText: true),
            findsNothing,
          );
          tester.state<NavigatorState>(find.byType(Navigator).first).pop();
          await tester.pumpAndSettle();
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets(
    'mobile model selector uses explicit initial model over global current model',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithOnlyTestProviders(tester);
        await settings.setCurrentModel('provider-0', 'provider-0-model-00');
        await _pumpModelSelector(
          tester,
          settings: settings,
          initialProviderKey: 'provider-6',
          initialModelId: 'provider-6-model-02',
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final stickyRect = tester.getRect(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
        );
        final modelText = find.text('provider-6-model-02');
        expect(modelText, findsOneWidget);

        final modelTile = find.ancestor(
          of: modelText,
          matching: find.byType(IosCardPress),
        );
        expect(modelTile, findsOneWidget);
        final modelRect = tester.getRect(modelTile);

        expect(
          modelRect.top,
          greaterThanOrEqualTo(stickyRect.bottom),
          reason:
              'Explicit initial model should drive first-open positioning, '
              'not the global current model.',
        );
        expect(_providerTabSelected(tester, 'provider-6'), isTrue);
        expect(_providerTabSelected(tester, 'provider-0'), isFalse);
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'mobile model selector keeps active provider sticky and bottom tab visible',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await _pumpModelSelector(tester, settings: settings);
        expect(find.byType(ScrollablePositionedList), findsOneWidget);

        for (var i = 0; i < 8; i++) {
          await tester.drag(
            find.byType(ScrollablePositionedList),
            const Offset(0, -260),
          );
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final stickyTextFinder = find.descendant(
          of: find.byKey(const ValueKey('model-selector-sticky-provider')),
          matching: find.byType(Text),
        );
        expect(stickyTextFinder, findsOneWidget);

        final stickyBox = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
        );
        expect((stickyBox.decoration as BoxDecoration).border, isNull);

        final stickyTitle = tester.widget<Text>(stickyTextFinder).data!;
        final providerIndex = RegExp(
          r'Provider (\d+) Long Name',
        ).firstMatch(stickyTitle)!.group(1)!;
        expect(providerIndex, isNot('0'));

        final chipRect = tester.getRect(
          find.byKey(
            ValueKey('model-selector-provider-tab-provider-$providerIndex'),
          ),
        );
        expect(chipRect.left, greaterThanOrEqualTo(0));
        expect(chipRect.right, lessThanOrEqualTo(390));
        expect(_providerTabSelected(tester, 'provider-0'), isTrue);
        expect(
          _providerTabSelected(tester, 'provider-$providerIndex'),
          isFalse,
        );
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'mobile model selector auto-scroll keeps current model below sticky provider header',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await settings.setCurrentModel('provider-6', 'provider-6-model-02');
        await _pumpModelSelector(tester, settings: settings);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final stickyRect = tester.getRect(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
        );
        final modelText = find.text('provider-6-model-02');
        expect(modelText, findsOneWidget);

        final modelTile = find.ancestor(
          of: modelText,
          matching: find.byType(IosCardPress),
        );
        expect(modelTile, findsOneWidget);
        final modelRect = tester.getRect(modelTile);

        expect(
          modelRect.top,
          greaterThanOrEqualTo(stickyRect.bottom),
          reason: 'Current model should not be hidden by the sticky provider.',
        );
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  // In the grouped list the card fits at 590 even though its bottom padding
  // is clipped. At 550 the card itself is clipped. The limited list fits whole.
  for (final (height, limited, shouldScroll) in const [
    (590.0, false, false),
    (550.0, false, true),
    (844.0, true, false),
  ]) {
    final behavior = shouldScroll
        ? 'reveals a partially visible selection'
        : 'leaves a fully visible selection in place';
    testWidgets(
      'opening the model selector $behavior (height=$height, limited=$limited)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(390, height);
        addTearDown(tester.view.reset);
        final settings = await _settingsWithOnlyTestProviders(tester);
        const modelId = 'provider-0-model-02';
        final offsets = <double>[];
        await _pumpModelSelector(
          tester,
          settings: settings,
          initialProviderKey: 'provider-0',
          initialModelId: modelId,
          limitProviderKey: limited ? 'provider-0' : null,
          onScrollUpdate: (notification) {
            final list = notification.context
                ?.findAncestorWidgetOfExactType<ScrollablePositionedList>();
            if (list != null) offsets.add(notification.metrics.pixels);
            return false;
          },
        );
        await tester.pumpAndSettle();
        try {
          final card = find.ancestor(
            of: find.text(modelId),
            matching: find.byType(IosCardPress),
          );
          final viewport = tester.getRect(
            find.byType(ScrollablePositionedList),
          );
          expect(
            tester.getRect(card).bottom,
            lessThanOrEqualTo(viewport.bottom),
          );
          // A short iOS list can overscroll and settle back at zero.
          expect(
            offsets,
            shouldScroll ? contains(isNot(isZero)) : everyElement(isZero),
          );
        } finally {
          await _dismissModelSelector(tester);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets(
    'mobile model selector keeps bottom current model fully visible without top alignment',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithLongSingleProvider(tester);
        await _pumpModelSelector(
          tester,
          settings: settings,
          limitProviderKey: 'provider-long',
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final listRect = tester.getRect(find.byType(ScrollablePositionedList));
        final modelText = find.text('provider-long-model-19');
        expect(modelText, findsOneWidget);

        final modelTile = find.ancestor(
          of: modelText,
          matching: find.byType(IosCardPress),
        );
        expect(modelTile, findsOneWidget);
        final modelRect = tester.getRect(modelTile);

        expect(
          modelRect.top,
          greaterThan(listRect.top + listRect.height * 0.45),
          reason:
              'Bottom current model should settle near the reachable bottom '
              'instead of being forced toward the top edge.',
        );
        expect(
          modelRect.bottom,
          lessThanOrEqualTo(listRect.bottom),
          reason: 'Bottom current model should remain fully visible.',
        );
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  for (final limited in [false, true]) {
    testWidgets('mobile model selector fully reveals a wrapped last selection '
        '(limited=$limited)', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithLongSingleProvider(tester);
        addTearDown(settings.dispose);
        for (final key in settings.providerConfigs.keys.toList()) {
          if (key != 'provider-long') {
            await settings.removeProviderConfig(key);
          }
        }
        const modelId = 'provider-long-model-19';
        const name =
            'openrouter/vendor-organization/long-context-multimodal-reasoning-'
            'extended-thinking-instruct-preview-128k-2026-11-04-experimental-'
            'with-tools-and-structured-output';
        final config = settings.getProviderConfig('provider-long');
        await settings.setProviderConfig(
          'provider-long',
          config.copyWith(
            modelOverrides: const {
              modelId: {'name': name},
            },
          ),
        );
        await _pumpModelSelector(
          tester,
          settings: settings,
          limitProviderKey: limited ? 'provider-long' : null,
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final nameFinder = find.text(name);
        expect(nameFinder, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: nameFinder, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        final listRect = tester.getRect(find.byType(ScrollablePositionedList));
        final tileRect = tester.getRect(
          find.ancestor(of: nameFinder, matching: find.byType(IosCardPress)),
        );
        final visibleTop = limited
            ? listRect.top
            : tester
                  .getRect(
                    find.byKey(
                      const ValueKey('model-selector-sticky-provider'),
                    ),
                  )
                  .bottom;
        expect(tileRect.top, greaterThanOrEqualTo(visibleTop));
        expect(tileRect.bottom, lessThanOrEqualTo(listRect.bottom));
        expect(tester.takeException(), isNull);
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    }, timeout: const Timeout(Duration(seconds: 20)));
  }

  testWidgets(
    'mobile model selector keeps reachable current model near the top',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithOnlyTestProviders(tester);
        await settings.setCurrentModel('provider-6', 'provider-6-model-03');
        await _pumpModelSelector(tester, settings: settings);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final listRect = tester.getRect(find.byType(ScrollablePositionedList));
        final modelText = find.text('provider-6-model-03');
        expect(modelText, findsOneWidget);

        final modelTile = find.ancestor(
          of: modelText,
          matching: find.byType(IosCardPress),
        );
        expect(modelTile, findsOneWidget);
        final modelRect = tester.getRect(modelTile);

        expect(
          modelRect.top,
          lessThan(listRect.top + listRect.height * 0.25),
          reason:
              'Reachable current model should keep the original top-biased '
              'auto-scroll position.',
        );
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'mobile model selector keeps provider headers visible with compact overlay',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await _pumpModelSelector(tester, settings: settings);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final stickyRect = tester.getRect(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
        );
        final seamCoverRect = tester.getRect(
          find.byKey(const ValueKey('model-selector-top-seam-cover')),
        );

        expect(stickyRect.height, lessThan(38));
        expect(seamCoverRect.height, 1);

        final currentProviderHeaderInList = find.descendant(
          of: find.byType(ScrollablePositionedList),
          matching: find.text('Provider 0 Long Name'),
        );
        expect(currentProviderHeaderInList, findsOneWidget);
        expect(
          _hasInvisibleAncestor(tester, currentProviderHeaderInList),
          isFalse,
        );

        final nextProviderHeaderInList = find.descendant(
          of: find.byType(ScrollablePositionedList),
          matching: find.text('Provider 1 Long Name'),
        );
        expect(nextProviderHeaderInList, findsOneWidget);
        expect(
          _hasInvisibleAncestor(tester, nextProviderHeaderInList),
          isFalse,
        );

        final listRect = tester.getRect(find.byType(ScrollablePositionedList));
        final nextHeaderRect = tester.getRect(nextProviderHeaderInList);
        expect(nextHeaderRect.top, greaterThanOrEqualTo(listRect.top));
        expect(nextHeaderRect.bottom, lessThanOrEqualTo(listRect.bottom));
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'mobile model selector does not reserve sticky space above favorites',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await settings.togglePinModel('provider-0', 'provider-0-model-00');
        await _pumpModelSelector(tester, settings: settings);
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        await tester.tap(find.byIcon(Lucide.Bookmark));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        expect(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
          findsNothing,
        );
        final seamCoverRect = tester.getRect(
          find.byKey(const ValueKey('model-selector-top-seam-cover')),
        );
        expect(seamCoverRect.height, 1);

        final favoritesHeader = find.descendant(
          of: find.byType(ScrollablePositionedList),
          matching: find.text('Favorites'),
        );
        expect(favoritesHeader, findsOneWidget);
        expect(_hasInvisibleAncestor(tester, favoritesHeader), isFalse);

        final listRect = tester.getRect(find.byType(ScrollablePositionedList));
        final favoritesRect = tester.getRect(favoritesHeader);
        expect(favoritesRect.top, lessThan(listRect.top + 20));
        expect(favoritesRect.bottom, greaterThan(listRect.top));
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  testWidgets(
    'mobile model selector omits sticky provider header when limited to one provider',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await settings.setCurrentModel('provider-6', 'provider-6-model-02');
        await _pumpModelSelector(
          tester,
          settings: settings,
          limitProviderKey: 'provider-6',
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        expect(
          find.byKey(const ValueKey('model-selector-sticky-provider')),
          findsNothing,
        );
        expect(find.text('provider-6-model-02'), findsOneWidget);
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  for (final (width, textScale, pinned) in const [
    (1200.0, 1.0, false),
    (480.0, 1.0, false),
    (480.0, 2.0, false),
    (320.0, 1.0, true),
  ]) {
    testWidgets(
      'desktop model selector keeps long names readable and selectable '
      '(width=$width, textScale=$textScale, pinned=$pinned)',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        for (final key in settings.providerConfigs.keys.toList()) {
          await settings.removeProviderConfig(key);
        }
        const providerKey = 'desktop-regression';
        const providerName = 'Provider';
        const modelId = 'long-model';
        const name =
            'vendor/long-context-multimodal-reasoning-extended-thinking-'
            'instruct-preview-128k-2026-11-04-experimental';
        await settings.setProviderConfig(
          providerKey,
          _providerConfig(providerKey, providerName, const [modelId]).copyWith(
            modelOverrides: const {
              modelId: {
                'name': name,
                'input': ['text', 'image', 'audio', 'video', 'pdf'],
                'output': ['text', 'image'],
                'abilities': ['tool', 'reasoning'],
                'contextWindow': 1000000,
              },
            },
          ),
        );
        await settings.setCurrentModel(providerKey, modelId);
        if (pinned) await settings.togglePinModel(providerKey, modelId);
        ModelSelection? selected;
        try {
          await _pumpModelSelector(
            tester,
            settings: settings,
            limitProviderKey: pinned ? null : providerKey,
            textScaler: TextScaler.linear(textScale),
            onSelected: (value) => selected = value,
          );
          await tester.pumpAndSettle();

          final nameFinder = find.text(pinned ? '$name | $providerName' : name);
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(of: nameFinder, matching: find.byType(RichText)),
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          final tile = find.ancestor(
            of: nameFinder,
            matching: find.byType(IosCardPress),
          );
          final capabilities = find.descendant(
            of: tile,
            matching: find.byType(ModelCapsulesRow),
          );
          expect(
            find.descendant(of: capabilities, matching: find.byType(Tooltip)),
            findsNWidgets(8),
          );
          expect(
            find.descendant(of: capabilities, matching: find.text('1M')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          final favorite = find
              .byKey(
                const ValueKey('desktop-model-favorite-$providerKey::$modelId'),
              )
              .first;
          await tester.ensureVisible(favorite);
          await tester.tap(favorite);
          await tester.pumpAndSettle();
          expect(settings.isModelPinned(providerKey, modelId), !pinned);
          expect(selected, isNull);

          final model = find.text(name).first;
          await tester.ensureVisible(model);
          await tester.tap(model);
          await tester.pumpAndSettle();
          expect(selected?.providerKey, providerKey);
          expect(selected?.modelId, modelId);
          expect(tester.takeException(), isNull);
        } finally {
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          if (navigator.canPop()) navigator.pop();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets(
      'model picker excludes embedding models from list, search, and favorites by default on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = platform == TargetPlatform.iOS
            ? const Size(390, 844)
            : const Size(1100, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        for (final key in settings.providerConfigs.keys.toList()) {
          await settings.removeProviderConfig(key);
        }

        await settings.setProviderConfig(
          'mixed',
          _providerConfig('mixed', 'Mixed Provider', [
            'gpt-4o',
            'gemini-2.5-flash-image',
            'text-embedding-3-small',
            'custom-vec-v1',
            'nomic-embed-chat',
          ]).copyWith(
            modelOverrides: const {
              'gemini-2.5-flash-image': {'name': 'Gemini chat image'},
              'custom-vec-v1': {
                'name': 'Custom explicit embedding',
                'type': 'embedding',
              },
              'nomic-embed-chat': {
                'name': 'Overridden chat model',
                'type': 'chat',
              },
            },
          ),
        );
        await settings.setProvidersOrder(const ['mixed']);
        await settings.setCurrentModel('mixed', 'gpt-4o');
        await settings.togglePinModel('mixed', 'text-embedding-3-small');
        await settings.togglePinModel('mixed', 'custom-vec-v1');
        await settings.togglePinModel('mixed', 'gpt-4o');

        try {
          await _pumpModelSelector(tester, settings: settings);
          await tester.pumpAndSettle();

          expect(find.textContaining('gpt-4o'), findsWidgets);
          expect(find.text('Gemini chat image'), findsOneWidget);
          expect(find.text('Overridden chat model'), findsOneWidget);
          expect(
            find.textContaining('text-embedding-3-small', findRichText: true),
            findsNothing,
          );
          expect(
            find.textContaining(
              'Custom explicit embedding',
              findRichText: true,
            ),
            findsNothing,
          );

          // Search by model ID and by provider name must not surface embeddings.
          await tester.enterText(find.byType(TextField), 'embedding');
          await tester.pumpAndSettle();
          expect(
            find.textContaining('text-embedding-3-small', findRichText: true),
            findsNothing,
          );
          expect(
            find.textContaining(
              'Custom explicit embedding',
              findRichText: true,
            ),
            findsNothing,
          );

          await tester.enterText(find.byType(TextField), 'Mixed Provider');
          await tester.pumpAndSettle();
          expect(find.textContaining('gpt-4o'), findsWidgets);
          expect(find.text('Gemini chat image'), findsOneWidget);
          expect(find.text('Overridden chat model'), findsOneWidget);
          expect(
            find.textContaining('text-embedding-3-small', findRichText: true),
            findsNothing,
          );
          expect(
            find.textContaining(
              'Custom explicit embedding',
              findRichText: true,
            ),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        } finally {
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          if (navigator.canPop()) navigator.pop();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'model picker omits embedding-only providers and handles all-embedding configs on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = platform == TargetPlatform.iOS
            ? const Size(390, 844)
            : const Size(1100, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        for (final key in settings.providerConfigs.keys.toList()) {
          await settings.removeProviderConfig(key);
        }

        await settings.setProviderConfig(
          'embed-only',
          _providerConfig('embed-only', 'Embedding Only Provider', [
            'text-embedding-3-large',
            'custom-embed',
          ]).copyWith(
            modelOverrides: const {
              'custom-embed': {'type': 'embedding'},
            },
          ),
        );
        await settings.setProviderConfig(
          'chat-only',
          _providerConfig('chat-only', 'Chat Only Provider', ['gpt-4.1']),
        );
        await settings.setProvidersOrder(const ['embed-only', 'chat-only']);
        await settings.setCurrentModel('chat-only', 'gpt-4.1');

        try {
          await _pumpModelSelector(tester, settings: settings);
          await tester.pumpAndSettle();

          expect(find.text('Embedding Only Provider'), findsNothing);
          expect(find.text('Chat Only Provider'), findsWidgets);
          expect(find.text('gpt-4.1'), findsOneWidget);
          expect(
            find.byKey(
              const ValueKey('model-selector-provider-tab-embed-only'),
            ),
            findsNothing,
          );
          if (platform == TargetPlatform.iOS) {
            expect(
              find.byKey(
                const ValueKey('model-selector-provider-tab-chat-only'),
              ),
              findsOneWidget,
            );
          }
          expect(tester.takeException(), isNull);

          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          if (navigator.canPop()) navigator.pop();
          await tester.pumpAndSettle();

          // All-embedding configuration renders cleanly without throwing.
          await settings.removeProviderConfig('chat-only');
          await settings.setProvidersOrder(const ['embed-only']);
          await _pumpModelSelector(tester, settings: settings);
          await tester.pumpAndSettle();

          expect(find.text('Embedding Only Provider'), findsNothing);
          expect(find.text('text-embedding-3-large'), findsNothing);
          expect(tester.takeException(), isNull);
        } finally {
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          if (navigator.canPop()) navigator.pop();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'model picker includes embedding models when includeEmbedding is true on $platform',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = platform == TargetPlatform.iOS
            ? const Size(390, 844)
            : const Size(1100, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        for (final key in settings.providerConfigs.keys.toList()) {
          await settings.removeProviderConfig(key);
        }

        await settings.setProviderConfig(
          'test-provider',
          _providerConfig('test-provider', 'Test Provider', [
            'gpt-4o',
            'text-embedding-3-small',
            'custom-vec-v1',
          ]).copyWith(
            modelOverrides: const {
              'custom-vec-v1': {
                'name': 'Custom explicit embedding',
                'type': 'embedding',
              },
            },
          ),
        );
        await settings.setProvidersOrder(const ['test-provider']);

        ModelSelection? selected;
        try {
          await _pumpModelSelector(
            tester,
            settings: settings,
            limitProviderKey: 'test-provider',
            includeEmbedding: true,
            onSelected: (value) => selected = value,
          );
          await tester.pumpAndSettle();

          expect(find.text('gpt-4o'), findsOneWidget);
          expect(find.text('text-embedding-3-small'), findsOneWidget);
          expect(find.text('Custom explicit embedding'), findsOneWidget);

          await tester.tap(find.text('text-embedding-3-small'));
          await tester.pumpAndSettle();
          expect(selected?.providerKey, 'test-provider');
          expect(selected?.modelId, 'text-embedding-3-small');
          expect(tester.takeException(), isNull);
        } finally {
          final navigator = tester.state<NavigatorState>(
            find.byType(Navigator).first,
          );
          if (navigator.canPop()) navigator.pop();
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  for (final layered in const [false, true]) {
    testWidgets(
      'mobile model selector paints every surface with the sheet colour '
      '(layered surfaces ${layered ? 'on' : 'off'})',
      (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        try {
          final settings = await _settingsWithProviders(tester);
          await _pumpModelSelector(
            tester,
            settings: settings,
            theme: layered
                ? buildLightThemeForScheme(
                    ColorScheme.fromSeed(seedColor: const Color(0xFF4D5C92)),
                    layeredSurfaces: true,
                  )
                : null,
          );
          await tester.pumpAndSettle(const Duration(milliseconds: 100));

          final sheetContext = tester.element(find.byType(BottomSheet));
          final sheetSurface = sheetContext.overlaySurface;
          final cardLayer = sheetContext.appColors.surfaceCard;
          expect(
            sheetSurface,
            layered ? equals(cardLayer) : isNot(cardLayer),
            reason:
                'The sheet must sit on the layer this mode selects, or the '
                'surface assertions below cannot fail.',
          );

          for (final key in const [
            'model-selector-header',
            'model-selector-list',
            'model-selector-bottom-tabs',
            'model-selector-sticky-provider',
            'model-selector-top-seam-cover',
          ]) {
            expect(
              _surfaceColor(tester, key),
              sheetSurface,
              reason:
                  '$key must follow the sheet surface, or the SafeArea bottom '
                  'inset shows a different shade underneath the list.',
            );
          }
        } finally {
          await _dismissModelSelector(tester);
          debugDefaultTargetPlatformOverride = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        }
      },
      timeout: const Timeout(Duration(seconds: 20)),
    );
  }

  testWidgets('desktop model selector pins hearts to a shared right edge', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    try {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider(createBusinessTestPreferences());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await settings.setProviderConfig(
        'capsule',
        ProviderConfig(
          id: 'capsule',
          enabled: true,
          name: 'Capsule',
          apiKey: '',
          baseUrl: '',
          providerType: ProviderKind.openai,
          models: const ['wide-ctx', 'narrow-ctx'],
          modelOverrides: const {
            'wide-ctx': {
              'name': 'Wide Context',
              'type': 'chat',
              'input': ['text', 'image'],
              'abilities': ['tool'],
              'contextWindow': 1000000,
            },
            'narrow-ctx': {
              'name': 'Narrow Context',
              'type': 'chat',
              'input': ['text', 'image'],
              'abilities': ['tool'],
              'contextWindow': 262144,
            },
          },
        ),
      );
      await settings.setProvidersOrder(const ['capsule']);
      await settings.setCurrentModel('capsule', 'wide-ctx');

      await _pumpModelSelector(
        tester,
        settings: settings,
        limitProviderKey: 'capsule',
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      expect(find.text('1M'), findsOneWidget);
      expect(find.text('262.1k'), findsOneWidget);

      final wideHeart = tester.getRect(
        find.byKey(const ValueKey('desktop-model-favorite-capsule::wide-ctx')),
      );
      final narrowHeart = tester.getRect(
        find.byKey(
          const ValueKey('desktop-model-favorite-capsule::narrow-ctx'),
        ),
      );
      expect(wideHeart.right, closeTo(narrowHeart.right, 0.5));
      expect(wideHeart.width, closeTo(narrowHeart.width, 0.5));
    } finally {
      final dialog = find.byType(Dialog);
      final general = find.byType(Material);
      if (dialog.evaluate().isNotEmpty) {
        Navigator.of(tester.element(dialog)).pop();
      } else if (general.evaluate().isNotEmpty) {
        final nav = Navigator.maybeOf(
          tester.element(find.byKey(const ValueKey('open-model-selector'))),
        );
        nav?.pop();
      }
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      debugDefaultTargetPlatformOverride = null;
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }
  }, timeout: const Timeout(Duration(seconds: 20)));
}
