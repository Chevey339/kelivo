import 'dart:io';
import "../../../support/business_test_harness.dart";
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/provider_oauth.dart';
import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/features/home/utils/model_display_helper.dart';
import 'package:Kelivo/core/models/media_creation.dart';
import 'package:Kelivo/core/models/model_spec.dart';
import 'package:Kelivo/shared/widgets/ios_checkbox.dart';
import 'package:Kelivo/features/model/pages/model_spec_edit_page.dart';
import 'package:Kelivo/features/model/widgets/model_select_sheet.dart';
import 'package:Kelivo/features/provider/pages/provider_detail_page.dart';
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

Future<SettingsProvider> _settingsForRail(int count) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsProvider(createBusinessTestPreferences());
  await settings.loaded;
  for (final key in {
    ...settings.providersOrder,
    ...settings.providerConfigs.keys,
  }) {
    await settings.setProviderConfig(
      key,
      settings.getProviderConfig(key).copyWith(enabled: false),
    );
  }
  final keys = List.generate(count, (i) => 'p-$i');
  for (final (i, key) in keys.indexed) {
    await settings.setProviderConfig(
      key,
      _providerConfig(key, 'Provider $i', ['$key-m0', '$key-m1']),
    );
  }
  await settings.setProvidersOrder(keys);
  await settings.setCurrentModel('p-0', 'p-0-m0');
  await settings.setMobileModelSelectorRightRail(true);
  await settings.setMobileModelSelectorTwoLine(true);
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
  String? initialProviderKey,
  String? initialModelId,
  CreationModelSlot? creationSlot,
  bool allowInherit = false,
  TextScaler textScaler = TextScaler.noScaling,
  ValueChanged<ModelSelection?>? onSelected,
  ValueChanged<List<ModelRoute>?>? onMultiSelected,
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
                  if (onMultiSelected != null) {
                    final l = AppLocalizations.of(context)!;
                    onMultiSelected(
                      await showChatModelMultiSelector(
                        context,
                        title: l.subagentModelChoices,
                        help: l.subagentModelChoicesHelp,
                        initial: settings.subagentModels,
                        limit: SettingsProvider.maxSubagentModels,
                      ),
                    );
                    return;
                  }
                  final selection = await showModelSelector(
                    context,
                    limitProviderKey: limitProviderKey,
                    creationSlot: creationSlot,
                    allowInherit: allowInherit,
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

  await tester.pump(const Duration(milliseconds: 500));
}

bool _providerTabSelected(WidgetTester tester, String providerKey) {
  final semantics = tester.widget<Semantics>(
    find.byKey(ValueKey('model-selector-provider-tab-$providerKey')),
  );
  return semantics.properties.selected ?? false;
}

Finder get _modelList => find.byKey(const ValueKey('model-selector-scroll'));

Future<void> _reopenModelSelector(WidgetTester tester) async {
  Navigator.of(tester.element(_modelList)).pop();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('open-model-selector')));
  await tester.pumpAndSettle();
}

class _CountingTextScaler extends TextScaler {
  const _CountingTextScaler(this.onScale);
  final VoidCallback onScale;

  @override
  double scale(double fontSize) {
    onScale();
    return fontSize;
  }

  @override
  double get textScaleFactor => 1;
}

/// Verify that even the final character has a visible layout box on a later line.
Offset _expectWrappedSuffix(WidgetTester tester, Finder name, String fullName) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: name, matching: find.byType(RichText)),
  );
  expect(paragraph.didExceedMaxLines, isFalse);
  final last = paragraph.getBoxesForSelection(
    TextSelection(
      baseOffset: fullName.length - 1,
      extentOffset: fullName.length,
    ),
  );
  expect(last, isNotEmpty);
  final first = paragraph
      .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 1))
      .first;
  expect(last.last.top, greaterThan(first.top));
  expect(last.last.bottom, lessThanOrEqualTo(paragraph.size.height + 1));
  final tile = find.ancestor(of: name, matching: find.byType(IosCardPress));
  expect(
    paragraph.localToGlobal(Offset(0, last.last.bottom)).dy,
    lessThanOrEqualTo(tester.getBottomLeft(tile).dy + 1),
  );
  return paragraph.localToGlobal(last.last.toRect().center);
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

class _LoopbackHttp extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('llama.cpp favorites show failed refresh until recovery', (
    tester,
  ) async {
    final settings = await _settingsWithOnlyTestProviders(tester);
    final server = (await tester.runAsync(
      () => HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    ))!;
    var offline = false;
    await tester.runAsync(() async {
      server.listen((request) async {
        if (offline) {
          request.response.statusCode = 503;
        } else {
          request.response.write(
            request.uri.path.endsWith('models')
                ? '{"data":[{"id":"local-model"}]}'
                : '{"model_alias":"local-model"}',
          );
        }
        await request.response.close();
      });
    });
    addTearDown(() => server.close(force: true));
    final config = ProviderConfig(
      id: 'provider-0',
      name: 'Local',
      apiKey: '',
      enabled: true,
      providerType: ProviderKind.openai,
      llamaCpp: true,
      baseUrl: 'http://127.0.0.1:${server.port}',
    );
    await settings.setProviderConfig(config.id, config);
    final catalog = config.llamaCatalog!;
    addTearDown(catalog.retire);
    Future<void> refresh() async {
      final result = await tester.runAsync(
        () => HttpOverrides.runWithHttpOverrides(
          () => catalog.refresh(config),
          _LoopbackHttp(),
        ),
      );
      expect(result, !offline);
      await tester.pumpAndSettle();
    }

    await refresh();
    await settings.togglePinModel(config.id, 'local-model');
    await _pumpModelSelector(tester, settings: settings);
    final l10n = AppLocalizations.of(tester.element(_modelList))!;
    final status = find.byTooltip(l10n.contextUsageStateFailedWithPrevious);
    expect(status, findsNothing);
    offline = true;
    await refresh();
    expect(status, findsWidgets);
    expect(settings.isModelPinned(config.id, 'local-model'), isTrue);
    offline = false;
    await refresh();
    expect(status, findsNothing);
    expect(settings.isModelPinned(config.id, 'local-model'), isTrue);
  });
  for (final twoLine in [false, true]) {
    testWidgets(
      'key group search selects the logical route and hides disabled favorites twoLine=$twoLine',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(twoLine ? 390 : 1080, 840);
        addTearDown(tester.view.reset);
        final settings = await _settingsForRail(1);
        addTearDown(settings.dispose);
        const provider = 'p-0';
        final cfg =
            _providerConfig(provider, 'Relay', [
              'writer',
              'writer#2',
              'writer#3',
            ]).copyWith(
              multiKeyEnabled: true,
              keyGroups: const [
                ApiKeyGroup(id: 'sale', name: 'Economy'),
                ApiKeyGroup(id: 'off', name: 'Offline', enabled: false),
              ],
              modelOverrides: const {
                'writer#2': {
                  'name': 'writer',
                  'apiModelId': 'writer',
                  'keyGroupId': 'sale',
                },
                'writer#3': {
                  'name': 'hidden',
                  'apiModelId': 'writer',
                  'keyGroupId': 'off',
                },
              },
            );
        await settings.setProviderConfig(provider, cfg);
        await settings.togglePinModel(provider, 'writer#3');
        await settings.setMobileModelSelectorTwoLine(twoLine);
        await settings.setCurrentModel(provider, 'writer#2');
        expect(getModelDisplayInfo(settings).modelDisplay, 'writer | Economy');
        ModelSelection? picked;
        await _pumpModelSelector(
          tester,
          settings: settings,
          onSelected: (v) => picked = v,
        );
        expect(find.textContaining('hidden', findRichText: true), findsNothing);
        await tester.enterText(find.byType(EditableText).first, 'economy');
        await tester.pumpAndSettle();
        final label = find.textContaining('Economy', findRichText: true);
        expect(label, findsOneWidget);
        await tester.tap(label);
        await tester.pumpAndSettle();
        expect(picked?.modelId, 'writer#2');
      },
      variant: TargetPlatformVariant.only(
        twoLine ? TargetPlatform.iOS : TargetPlatform.macOS,
      ),
    );
  }

  testWidgets(
    'multi-select limits choices without remeasuring the catalog or reordering favorites',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      const provider = 'provider-0';
      final names = List.generate(500, (i) => 'writer-$i');
      await settings.setProviderConfig(
        provider,
        _providerConfig(provider, 'Writers', names),
      );
      for (final name in names.take(2)) {
        await settings.togglePinModel(provider, name);
      }
      await settings.setSubagentModels([
        for (final name in names.skip(2).take(11))
          (providerKey: provider, modelId: name),
      ]);
      // Built-in defaults can appear in the provider order without a saved
      // config. Delegation can't dispatch to such a placeholder.
      expect(settings.providersOrder, contains('KelivoIN'));
      expect(settings.providerConfigs.containsKey('KelivoIN'), isFalse);
      var scaleCalls = 0;
      List<ModelRoute>? result;
      await _pumpModelSelector(
        tester,
        settings: settings,
        textScaler: _CountingTextScaler(() => scaleCalls++),
        onMultiSelected: (models) => result = models,
      );
      try {
        final l = AppLocalizations.of(tester.element(_modelList))!;
        await tester.enterText(find.byType(EditableText), 'KelivoIN');
        await tester.pumpAndSettle();
        expect(find.text(l.modelSelectSheetNoMatches), findsOneWidget);
        await tester.enterText(find.byType(EditableText), '');
        await tester.pumpAndSettle();
        expect(find.text(l.modelSelectSheetDragToReorder), findsNothing);
        expect(find.byTooltip(l.modelSelectSheetFavoriteTooltip), findsNothing);
        Finder boxes(String name) => find.byWidgetPredicate(
          (w) => w is IosCheckbox && w.semanticLabel == name,
        );
        scaleCalls = 0;
        await tester.tap(boxes('writer-0').first);
        await tester.pumpAndSettle();
        expect(scaleCalls, lessThan(names.length));
        expect(
          tester.widgetList<IosCheckbox>(boxes('writer-0')).map((w) => w.value),
          [true, true],
        );
        expect(
          tester.widget<IosCheckbox>(boxes('writer-1').first).onChanged,
          isNull,
        );
        await tester.tap(boxes('writer-0').last);
        await tester.pumpAndSettle();
        await tester.tap(boxes('writer-1').first);
        await tester.pumpAndSettle();
        // In multi-select, Shift+Tab from search reaches Done.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(result, hasLength(12));
        expect(result!.last, (providerKey: provider, modelId: 'writer-1'));
        expect(settings.pinnedModels.toList(), [
          '$provider::writer-0',
          '$provider::writer-1',
        ]);
      } finally {
        if (_modelList.evaluate().isNotEmpty) {
          Navigator.of(tester.element(_modelList)).pop();
          await tester.pumpAndSettle();
        }
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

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
      expect(top, closeTo(844 * .15, 1));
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
      await tester.tap(find.byType(EditableText));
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
                'bocha-jev-v1',
                'gemini-2.5-flash-image',
              ],
              disabledModels: {'disabled-model'},
              modelOverrides: {
                'gpt-image-2': {'name': 'Standalone image'},
                'sora-2': {'name': 'Standalone video'},
                'bocha-jev-v1': {'type': 'decision', 'name': 'Decision model'},
                'gemini-2.5-flash-image': {'name': 'Gemini chat image'},
              },
            ),
          );
          // Old/imported favorites must not bypass the disabled-model filter.
          await settings.togglePinModel('oauth', 'disabled-model');
          await settings.togglePinModel('oauth', 'gpt-image-2');
          await settings.togglePinModel('oauth', 'sora-2');
          await settings.togglePinModel('oauth', 'bocha-jev-v1');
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
          expect(find.text('Decision model'), findsNothing);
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

        final viewport = tester.getRect(_modelList);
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
          greaterThanOrEqualTo(viewport.top),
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
    'mobile provider dock follows scrolling and brings the active tab into view',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithOnlyTestProviders(tester);
        await _pumpModelSelector(tester, settings: settings);
        expect(_modelList, findsOneWidget);

        for (var i = 0; i < 8; i++) {
          await tester.drag(_modelList, const Offset(0, -260));
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        final active = settings.providersOrder.singleWhere(
          (key) =>
              find
                  .byKey(ValueKey('model-selector-provider-tab-$key'))
                  .evaluate()
                  .isNotEmpty &&
              _providerTabSelected(tester, key),
        );
        expect(active, isNot('provider-0'));
        final chipRect = tester.getRect(
          find.byKey(ValueKey('model-selector-provider-tab-$active')),
        );
        expect(chipRect.left, greaterThanOrEqualTo(0));
        expect(chipRect.right, lessThanOrEqualTo(390));
      } finally {
        await _dismissModelSelector(tester);
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  // At 590 the third row fits above the bottom fade. A shorter sheet clips it.
  for (final (height, limited, shouldScroll) in const [
    (590.0, false, false),
    (400.0, false, true),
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
                ?.findAncestorWidgetOfExactType<CustomScrollView>();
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
          final viewport = tester.getRect(_modelList);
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

        final listRect = tester.getRect(_modelList);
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
    testWidgets(
      'mobile model selector keeps a long last selection visible and accessible '
      '(limited=$limited)',
      (tester) async {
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
          _expectWrappedSuffix(tester, nameFinder, name);
          final listRect = tester.getRect(_modelList);
          final tileRect = tester.getRect(
            find.ancestor(of: nameFinder, matching: find.byType(IosCardPress)),
          );
          expect(tileRect.top, greaterThanOrEqualTo(listRect.top));
          expect(tileRect.bottom, lessThanOrEqualTo(listRect.bottom));
          expect(tester.takeException(), isNull);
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

        final listRect = tester.getRect(_modelList);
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

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets('a removed selection reveals its provider on $platform', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = platform == TargetPlatform.iOS
          ? const Size(390, 844)
          : const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(
        tester,
        settings: settings,
        initialProviderKey: 'provider-8',
        initialModelId: 'removed',
      );
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      try {
        final heading = find.byKey(const ValueKey('model-section-provider-8'));
        expect(heading.hitTestable(), findsOneWidget);
      } finally {
        nav.pop();
        await tester.pumpAndSettle();
      }
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('a wide iPad keeps touch access to model editing', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1366, 1024);
    addTearDown(tester.view.reset);
    final settings = await _settingsWithOnlyTestProviders(tester);
    await _pumpModelSelector(tester, settings: settings);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    try {
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.longPress(find.text('provider-0-model-00'));
      await tester.pumpAndSettle();
      expect(find.byType(ModelSpecEditPage), findsOneWidget);
    } finally {
      nav.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'the provider dock follows search results at scroll offset zero',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(tester, settings: settings);
      try {
        final search = find.byType(EditableText);
        expect(_providerTabSelected(tester, 'provider-0'), isTrue);
        await tester.enterText(search, 'Provider 7 Long Name');
        await tester.pumpAndSettle();
        expect(find.text('provider-7-model-00').hitTestable(), findsOneWidget);
        expect(_providerTabSelected(tester, 'provider-7'), isTrue);
        await tester.enterText(search, '');
        await tester.pumpAndSettle();
        expect(_providerTabSelected(tester, 'provider-0'), isTrue);
      } finally {
        await _dismissModelSelector(tester);
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('mobile dock temporarily reveals a collapsed provider', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = await _settingsWithOnlyTestProviders(tester);
    await _pumpModelSelector(tester, settings: settings);
    await tester.tap(find.byTooltip('Collapse all groups'));
    await tester.pumpAndSettle();
    expect(find.text('provider-0-model-00'), findsNothing);
    final tab = find.byKey(
      const ValueKey('model-selector-provider-tab-provider-4'),
    );
    await tester.ensureVisible(tab);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(find.text('provider-4-model-00').hitTestable(), findsOneWidget);
    expect(_providerTabSelected(tester, 'provider-4'), isTrue);
    // Saving another group must not also save the temporary dock expansion.
    final next = find.byKey(const ValueKey('model-section-provider-5'));
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    await _reopenModelSelector(tester);
    expect(find.text('provider-4-model-00'), findsNothing);
    expect(find.text('provider-5-model-00'), findsOneWidget);
    await _dismissModelSelector(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'a provider-limited mobile picker opens on the current model without a dock',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      try {
        final settings = await _settingsWithProviders(tester);
        await settings.setCurrentModel('provider-6', 'provider-6-model-02');
        await settings.setModelSelectorGroupsCollapsed([
          'provider-6',
        ], collapsed: true);
        await _pumpModelSelector(
          tester,
          settings: settings,
          limitProviderKey: 'provider-6',
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 100));

        expect(
          find.byKey(const ValueKey('model-selector-bottom-tabs')),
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
          _expectWrappedSuffix(tester, nameFinder, name);
          expect(
            find.ancestor(
              of: nameFinder,
              matching: find.byTooltip('$name\n$modelId'),
            ),
            findsNothing,
          );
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
          await tester.pumpAndSettle();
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

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    final desktop = platform == TargetPlatform.macOS;
    testWidgets(
      'models differing only in a wrapped suffix can be picked on $platform',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1100, 800)
            : const Size(390, 844);
        addTearDown(tester.view.reset);
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        const provider = 'channel';
        const prefix = 'seed-2.1-turbo';
        final stem = prefix + List.filled(8, '1234567890').join();
        final ids = ['${stem}A', '${stem}B'];
        await settings.setProviderConfig(
          provider,
          _providerConfig(provider, 'Channel', ids).copyWith(
            modelOverrides: {
              for (final id in ids)
                id: {
                  'input': ['text', 'image'],
                  'abilities': ['reasoning', 'tool'],
                  'contextWindow': 256000,
                },
            },
          ),
        );
        await settings.setProvidersOrder([provider]);
        await settings.togglePinModel(provider, ids.last);

        for (final id in ids) {
          ModelSelection? selection;
          await _pumpModelSelector(
            tester,
            settings: settings,
            onSelected: (result) => selection = result,
          );
          await tester.enterText(find.byType(EditableText), prefix);
          await tester.pumpAndSettle();
          final regular = find.text(ids.first);
          final favorite = find.text('${ids.last} | Channel');
          expect(
            tester.getTopLeft(regular).dx,
            closeTo(tester.getTopLeft(favorite).dx, .01),
          );
          Finder heart(String modelId) => find.byKey(
            ValueKey(
              '${desktop ? 'desktop' : 'mobile'}-model-favorite-$provider::$modelId',
            ),
          );
          expect(
            tester.getCenter(heart(ids.first)).dx,
            closeTo(tester.getCenter(heart(ids.last)).dx, .01),
          );
          final row = id == ids.first ? regular : favorite;
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          expect(
            tester.getCenter(heart(id)).dy,
            closeTo(tester.getCenter(row).dy, .5),
          );
          final suffix = _expectWrappedSuffix(tester, row, id);
          expect(tester.getRect(_modelList).contains(suffix), isTrue);
          await tester.tapAt(suffix);
          await tester.pumpAndSettle();
          expect(selection?.providerKey, provider);
          expect(selection?.modelId, id);
        }
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'search, capability counts, favorites and reset compose on $platform',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1100, 800)
            : const Size(390, 844);
        addTearDown(tester.view.reset);
        final settings = await _settingsWithOnlyTestProviders(tester);
        for (final key in settings.providerConfigs.keys.toList()) {
          await settings.removeProviderConfig(key);
        }
        await settings.setProviderConfig(
          'garden',
          _providerConfig('garden', 'Garden', ['alias', 'text-only']).copyWith(
            modelOverrides: const {
              'alias': {
                'name': 'Orchid',
                'apiModelId': 'orchid-upstream',
                'input': ['text', 'image'],
                'abilities': ['reasoning', 'tool'],
              },
              'text-only': {
                'name': 'Daisy',
                'input': ['text'],
                'abilities': <String>[],
              },
            },
          ),
        );
        await settings.setProvidersOrder(['garden']);
        await settings.togglePinModel('garden', 'alias');
        ModelSelection? selection;
        await _pumpModelSelector(
          tester,
          settings: settings,
          allowInherit: true,
          onSelected: (value) => selection = value,
        );
        await tester.enterText(find.byType(EditableText), 'Garden');
        await tester.pumpAndSettle();
        final vision = find.byKey(const ValueKey('model-filter-vision'));
        expect(
          find.descendant(of: vision, matching: find.text('1')),
          findsOneWidget,
        );
        await tester.ensureVisible(vision);
        await tester.tap(vision);
        await tester.pumpAndSettle();
        expect(find.text('Daisy'), findsNothing);
        await tester.enterText(find.byType(EditableText), 'GARDEN');
        await tester.pumpAndSettle();
        expect(find.text('Orchid').hitTestable(), findsOneWidget);
        await tester.enterText(find.byType(EditableText), 'absent-id');
        await tester.pumpAndSettle();
        expect(find.text('No matching models'), findsOneWidget);
        expect(find.text('Follow assistant default model'), findsNothing);
        await tester.tap(find.text('Clear filters'));
        await tester.pumpAndSettle();
        expect(find.text('Daisy'), findsOneWidget);
        final favorites = find.byKey(const ValueKey('model-filter-favorites'));
        await tester.ensureVisible(favorites);
        await tester.tap(favorites);
        await tester.pumpAndSettle();
        expect(find.text('Daisy'), findsNothing);
        expect(find.text('Orchid'), findsOneWidget);
        await tester.enterText(find.byType(EditableText), 'UPSTREAM');
        await tester.pumpAndSettle();
        expect(find.text('Orchid'), findsOneWidget);
        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(
              tester.element(_modelList),
            ).clearButtonTooltip,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          isEmpty,
        );
        await tester.tap(find.text('Follow assistant default model'));
        await tester.pumpAndSettle();
        expect(selection?.isInherit, isTrue);
        expect(_modelList, findsNothing);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'favorite handle reorders and persists visible pins on $platform',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = desktop
            ? const Size(1100, 800)
            : const Size(390, 844);
        addTearDown(tester.view.reset);
        final prefs = createBusinessTestPreferences();
        final settings = SettingsProvider(prefs);
        await settings.loaded;
        const pk = 'reorder';
        const thirdName =
            'vendor/extended-thinking-instruct-long-context-'
            'third-model-with-structured-output-and-tools';
        await settings.setProviderConfig(
          pk,
          _providerConfig(pk, 'Library', [
            'one',
            'hidden',
            'two',
            'three',
          ]).copyWith(
            disabledModels: {'hidden'},
            modelOverrides: const {
              'three': {'name': thirdName},
            },
          ),
        );
        await settings.setProvidersOrder([pk]);
        await settings.setCurrentModel(pk, 'one');
        for (final id in ['one', 'hidden', 'two', 'three']) {
          await settings.togglePinModel(pk, id);
        }
        await _pumpModelSelector(tester, settings: settings);
        final favoritesHeader = find.byKey(
          const ValueKey('model-section-favorites'),
        );
        await tester.tap(favoritesHeader);
        await tester.pumpAndSettle();
        expect(find.text('one | Library'), findsNothing);
        await tester.tap(favoritesHeader);
        await tester.pumpAndSettle();
        final grip = find.byKey(const ValueKey('model-grip-reorder::one'));
        final firstName = find.text('one | Library');
        final lastTile = find.ancestor(
          of: find.text('$thirdName | Library'),
          matching: find.byType(IosCardPress),
        );
        final gesture = await tester.createGesture(
          kind: desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
        );
        await gesture.addPointer(location: Offset.zero);
        if (desktop) {
          final nameX = tester.getTopLeft(find.text('one')).dx;
          expect(tester.getTopLeft(firstName).dx, closeTo(nameX, .01));
          expect(grip.hitTestable(), findsNothing);

          await tester.tap(find.text('Drag to reorder'));
          await tester.pumpAndSettle();
          expect(grip.hitTestable(), findsOneWidget);
          expect(tester.getTopLeft(firstName).dx, closeTo(nameX, .01));
          await tester.tap(find.text('Done'));
          await tester.pumpAndSettle();
          expect(grip.hitTestable(), findsNothing);

          await gesture.moveTo(tester.getCenter(firstName));
          await tester.pump();
          expect(grip.hitTestable(), findsOneWidget);
          expect(tester.getTopLeft(firstName).dx, closeTo(nameX, .01));
        } else {
          expect(grip, findsNothing);
          await tester.tap(find.text('Sort'));
          await tester.pumpAndSettle();
        }
        await gesture.moveTo(tester.getCenter(grip));
        await tester.pump();
        await gesture.down(tester.getCenter(grip));
        await tester.pump();
        final origin = tester.getCenter(grip);
        final draggedTile = find.ancestor(
          of: firstName,
          matching: find.byType(IosCardPress),
        );
        final dropY =
            tester.getBottomLeft(lastTile).dy +
            tester.getSize(draggedTile).height;
        for (var dy = 0.0; origin.dy + dy < dropY; dy += 10) {
          await gesture.moveTo(origin + Offset(0, dy));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.moveTo(Offset(origin.dx, dropY));
        await tester.pumpAndSettle();
        await gesture.up();
        await tester.pumpAndSettle();
        await gesture.removePointer();
        const ordered = [
          'reorder::two',
          'reorder::hidden',
          'reorder::three',
          'reorder::one',
        ];
        expect(settings.pinnedModels.toList(), ordered);
        expect(prefs.getStringList('pinned_models_v1'), ordered);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        navigator.pop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('open-model-selector')));
        await tester.pumpAndSettle();
        expect(
          tester.getCenter(find.text('two | Library')).dy,
          lessThan(tester.getCenter(find.text('one | Library')).dy),
        );
        final row = find.text('two | Library');
        if (desktop) {
          await tester.tap(
            row,
            buttons: kSecondaryMouseButton,
            kind: PointerDeviceKind.mouse,
          );
        } else {
          await tester.longPress(row);
        }
        await tester.pumpAndSettle();
        expect(
          desktop
              ? find.byKey(const ValueKey('model-spec-edit-dialog'))
              : find.byType(ModelSpecEditPage),
          findsOneWidget,
        );
        navigator.pop();
        await tester.pumpAndSettle();
        expect(_modelList, findsOneWidget);
        navigator.pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    testWidgets('only manual folds survive reopening on $platform', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = platform == TargetPlatform.iOS
          ? const Size(390, 844)
          : const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await settings.togglePinModel('provider-0', 'provider-0-model-01');
      await _pumpModelSelector(tester, settings: settings);
      final first = find.byKey(const ValueKey('model-section-provider-0'));
      final favorites = find.byKey(const ValueKey('model-section-favorites'));
      final model = find.text('provider-0-model-00');
      final favorite = find.text('provider-0-model-01 | Provider 0 Long Name');
      final otherModel = find.text('provider-1-model-00');
      final search = find.byType(EditableText);
      try {
        expect(favorite, findsOneWidget);
        await tester.tap(favorites);
        await tester.pumpAndSettle();
        await tester.tap(first);
        await tester.pumpAndSettle();
        await _reopenModelSelector(tester);
        expect(favorite, findsNothing);
        expect(model, findsNothing);
        expect(otherModel.hitTestable(), findsOneWidget);

        await tester.enterText(search, 'provider-');
        await tester.pumpAndSettle();
        expect(model, findsOneWidget);
        await tester.tap(find.byTooltip('Collapse all groups'));
        await tester.pumpAndSettle();
        expect(otherModel, findsNothing);
        await tester.enterText(search, '');
        await tester.pumpAndSettle();
        expect(model, findsNothing);
        expect(otherModel.hitTestable(), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('model-filter-favorites')));
        await tester.pumpAndSettle();
        expect(find.text('provider-0-model-01'), findsOneWidget);
        await tester.tap(first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Expand all groups'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('model-filter-all')));
        await tester.pumpAndSettle();
        expect(model, findsNothing);
        expect(favorite, findsNothing);

        await tester.tap(first);
        await tester.pumpAndSettle();
        await _reopenModelSelector(tester);
        expect(model.hitTestable(), findsOneWidget);
        expect(favorite, findsNothing);
        await tester.tap(find.byTooltip('Collapse all groups'));
        await tester.pumpAndSettle();
        await _reopenModelSelector(tester);
        await tester.tap(find.byTooltip('Expand all groups'));
        await tester.pumpAndSettle();
        await _reopenModelSelector(tester);
        expect(model.hitTestable(), findsOneWidget);
        expect(favorite, findsOneWidget);
      } finally {
        Navigator.of(tester.element(_modelList)).pop();
        await tester.pumpAndSettle();
      }
    }, variant: TargetPlatformVariant.only(platform));

    testWidgets('single and bulk folds animate and can reverse on $platform', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = platform == TargetPlatform.iOS
          ? const Size(390, 844)
          : const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(tester, settings: settings);
      final first = find.byKey(const ValueKey('model-section-provider-0'));
      final second = find.byKey(const ValueKey('model-section-provider-1'));
      double secondTop() => tester.getTopLeft(second).dy;
      final expanded = secondTop();
      try {
        await tester.tap(first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 65));
        final between = secondTop();
        await tester.pumpAndSettle();
        final collapsed = secondTop();
        expect(between, greaterThan(collapsed));
        expect(between, lessThan(expanded));
        expect(find.text('provider-0-model-00'), findsNothing);

        await tester.tap(find.byTooltip('Collapse all groups'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Expand all groups'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 65));
        final opening = secondTop();
        expect(opening, greaterThan(collapsed));
        expect(opening, lessThan(expanded));
        await tester.tap(first);
        await tester.pump();
        expect(secondTop(), closeTo(opening, 1));
        await tester.pumpAndSettle();
        expect(secondTop(), closeTo(collapsed, 1));
        expect(find.text('provider-0-model-00'), findsNothing);
        expect(find.text('provider-1-model-00').hitTestable(), findsOneWidget);
      } finally {
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets('reduced motion folds a provider on the first frame', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final settings = await _settingsWithOnlyTestProviders(tester);
    await _pumpModelSelector(tester, settings: settings);
    try {
      final first = find.byKey(const ValueKey('model-section-provider-0'));
      await tester.tap(first);
      await tester.pump();
      expect(find.text('provider-0-model-00'), findsNothing);
      await tester.tap(first);
      await tester.pump();
      expect(find.text('provider-0-model-00').hitTestable(), findsOneWidget);
    } finally {
      await _dismissModelSelector(tester);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('search reuses row heights until the picker width changes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 800);
    addTearDown(tester.view.reset);
    final settings = SettingsProvider(createBusinessTestPreferences());
    await settings.loaded;
    final names = [
      for (var i = 0; i < 360; i++)
        'vendor/seed-2.1-turbo-extended-context-preview-$i',
    ];
    const pk = 'cached-heights';
    await settings.setProviderConfig(pk, _providerConfig(pk, 'Catalog', names));
    var scaleCalls = 0;
    final scaler = _CountingTextScaler(() => scaleCalls++);
    await _pumpModelSelector(
      tester,
      settings: settings,
      limitProviderKey: pk,
      textScaler: scaler,
    );
    try {
      final search = find.byType(EditableText);
      await tester.enterText(search, 'seed');
      await tester.pumpAndSettle();
      scaleCalls = 0;
      await tester.enterText(search, 'seed-2');
      await tester.pumpAndSettle();
      // Laying out every match would scale the text at least once per model.
      expect(scaleCalls, lessThan(names.length));
      final first = find.text(names.first);
      final widthBefore = tester.getSize(first).width;
      tester.view.physicalSize = const Size(320, 800);
      await tester.pumpAndSettle();
      expect(tester.getSize(first).width, lessThan(widthBefore));
      _expectWrappedSuffix(tester, first, names.first);
    } finally {
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      settings.dispose();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'desktop shares one highlight across models, providers and keyboard navigation',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      await _pumpModelSelector(tester, settings: settings);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      try {
        const name = 'provider-0-model-01';
        final tile = find.ancestor(
          of: find.text(name),
          matching: find.byType(IosCardPress),
        );
        final group = find.byKey(const ValueKey('model-section-provider-1'));
        final other = find.ancestor(
          of: find.text('provider-0-model-02'),
          matching: find.byType(IosCardPress),
        );
        final untouched = tester.widget<IosCardPress>(other);
        Color? fill(Finder target) =>
            tester.widget<IosCardPress>(target).baseColor;

        await mouse.moveTo(tester.getCenter(tile));
        await tester.pump(const Duration(seconds: 1));
        expect(fill(tile), isNot(Colors.transparent));
        expect(find.text(name), findsOneWidget);
        await mouse.moveTo(tester.getCenter(group));
        await tester.pump();
        expect(fill(tile), Colors.transparent);
        expect(fill(group), isNot(Colors.transparent));
        expect(tester.widget<IosCardPress>(other), same(untouched));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        final next = find.ancestor(
          of: find.text('provider-1-model-00'),
          matching: find.byType(IosCardPress),
        );
        expect(fill(next), isNot(Colors.transparent));
        expect(fill(group), Colors.transparent);
        await mouse.moveTo(tester.getCenter(tile));
        await tester.pump();
        expect(fill(next), Colors.transparent);
        expect(fill(tile), isNot(Colors.transparent));
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(fill(tile), Colors.transparent);
      } finally {
        await mouse.removePointer();
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('Enter on opening confirms the model the picker revealed', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 800);
    addTearDown(tester.view.reset);
    final settings = await _settingsWithOnlyTestProviders(tester);
    const provider = 'provider-8';
    const model = 'provider-8-model-03';
    ModelSelection? picked;
    await _pumpModelSelector(
      tester,
      settings: settings,
      initialProviderKey: provider,
      initialModelId: model,
      onSelected: (v) => picked = v,
    );
    expect(find.text(model).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked?.providerKey, provider);
    expect(picked?.modelId, model);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Enter on a favorite being sorted keeps the picker open', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 800);
    addTearDown(tester.view.reset);
    final settings = await _settingsWithOnlyTestProviders(tester);
    const provider = 'provider-0';
    const id = 'provider-0-model-00';
    await settings.togglePinModel(provider, id);
    await settings.togglePinModel(provider, 'provider-0-model-01');
    ModelSelection? picked;
    await _pumpModelSelector(
      tester,
      settings: settings,
      onSelected: (v) => picked = v,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    try {
      await tester.tap(find.text('Drag to reorder'));
      await tester.pumpAndSettle();
      await mouse.moveTo(
        tester.getCenter(find.text('$id | Provider 0 Long Name')),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(_modelList, findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.text(id)));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked?.modelId, id);
    } finally {
      await mouse.removePointer();
      if (navigator.canPop()) navigator.pop();
      await tester.pumpAndSettle();
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
    'desktop search arrows fold and enter selects the highlighted model',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 800);
      addTearDown(tester.view.reset);
      final settings = await _settingsWithOnlyTestProviders(tester);
      ModelSelection? picked;
      await _pumpModelSelector(
        tester,
        settings: settings,
        onSelected: (value) => picked = value,
      );
      final field = find.byType(EditableText);
      await tester.enterText(field, 'no matches');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('provider-0-model-00'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked?.providerKey, 'provider-0');
      expect(picked?.modelId, 'provider-0-model-01');
      await tester.tap(find.byKey(const ValueKey('open-model-selector')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_modelList, findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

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
      expect(find.text('262.1K'), findsOneWidget);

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

  testWidgets(
    'mobile two-line layout places badges below long relay names and centers row',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      SharedPreferences.setMockInitialValues({});
      final settings = SettingsProvider(createBusinessTestPreferences());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      const longName = '[官逆·0.3x] google/gemini-3.1-pro-preview-05-06';
      await settings.setProviderConfig(
        'relay',
        ProviderConfig(
          id: 'relay',
          enabled: true,
          name: 'NewAPI',
          apiKey: '',
          baseUrl: '',
          providerType: ProviderKind.openai,
          models: const ['relay-gemini'],
          modelOverrides: const {
            'relay-gemini': {
              'name': longName,
              'type': 'chat',
              'input': ['text', 'image', 'audio', 'video', 'pdf'],
              'output': ['text', 'image'],
              'abilities': ['tool', 'reasoning'],
              'contextWindow': 1000000,
            },
          },
        ),
      );
      await settings.setProvidersOrder(const ['relay']);
      await settings.togglePinModel('relay', 'relay-gemini');
      await settings.setCurrentModel('relay', 'relay-gemini');
      await settings.setMobileModelSelectorTwoLine(true);

      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();

      // Name appears in both Favorites and NewAPI, without inline "| NewAPI".
      expect(find.textContaining(' | NewAPI'), findsNothing);
      expect(find.text('· NewAPI'), findsOneWidget);

      final nameFinder = find.text(longName).first;
      final ctxFinder = find.text('1M').first;
      // Capability capsules sit below the model name on line 2.
      expect(
        tester.getTopLeft(ctxFinder).dy,
        greaterThan(tester.getBottomLeft(nameFinder).dy - 1),
      );
      // Row gives the name wide room instead of crushing it to ~112px.
      expect(tester.getSize(nameFinder).width, greaterThan(220));

      // Give the badges a quarter pixel less than their natural one-line width.
      // Flutter Wrap uses the same fractional boundary as the sliver extent.
      await settings.setMobileModelSelectorRightRail(true);
      tester.view.physicalSize = const Size(480, 844);
      await tester.pumpAndSettle();
      final wrap = tester.renderObject<RenderWrap>(
        find
            .descendant(
              of: find.byType(ModelCapsulesRow).first,
              matching: find.byType(Wrap),
            )
            .first,
      );
      final children = wrap.getChildrenAsList();
      final natural =
          children.fold<double>(0, (width, child) => width + child.size.width) +
          (children.length - 1) * wrap.spacing;
      tester.view.physicalSize = Size(
        480 + natural - .25 - wrap.constraints.maxWidth,
        844,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await _dismissModelSelector(tester);
    },
  );

  testWidgets(
    'scrubbing preserves collapsed groups even when tapping the rail can expand them',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final settings = await _settingsForRail(22);
      await settings.setMobileModelSelectorAutoExpand(true);
      await settings.setModelSelectorGroupsCollapsed(
        settings.providersOrder,
        collapsed: true,
      );

      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('model-selector-bottom-tabs')),
        findsNothing,
      );
      final rail = find.byKey(const ValueKey('model-selector-rail'));
      expect(rail, findsOneWidget);

      // Drag vertically from near top of the overflowing 22-provider rail down to bottom.
      final railRect = tester.getRect(rail);
      final gesture = await tester.startGesture(
        Offset(railRect.center.dx, railRect.top + 24),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('p-0-m0'), findsNothing);
      await gesture.moveTo(Offset(railRect.center.dx, railRect.center.dy));
      await tester.pump();
      // Pausing mid-drag must not convert the gesture into a long press.
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      expect(find.byType(ProviderDetailPage), findsNothing);
      final scroll = tester.widget<CustomScrollView>(_modelList).controller!;
      final middleOffset = scroll.offset;
      expect(middleOffset, greaterThan(0));
      final modelNames = find.textContaining(RegExp(r'^p-\d+-m\d+$'));
      expect(modelNames, findsNothing);
      await gesture.moveTo(Offset(railRect.center.dx, railRect.bottom - 20));
      await tester.pump();

      // Callout appears while scrubbing and lands on the final provider.
      final callout = find.byKey(const ValueKey('model-selector-rail-callout'));
      expect(callout, findsOneWidget);
      final calloutTexts = tester
          .widgetList<Text>(
            find.descendant(of: callout, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      expect(calloutTexts, contains('Provider 21'), reason: '$calloutTexts');
      expect(calloutTexts, contains('22/22'), reason: '$calloutTexts');
      expect(calloutTexts, isNot(contains('Expanded')));

      await tester.pump(const Duration(milliseconds: 16));
      expect(scroll.offset, greaterThan(middleOffset));
      expect(settings.collapsedModelSelectorGroups, contains('p-21'));

      // Releasing must keep the callout at its vertical position while fading
      // out rather than jumping to the vertical center.
      final calloutTopBeforeRelease = tester.getTopLeft(callout).dy;
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 260));
      expect(
        tester.getTopLeft(callout).dy,
        closeTo(calloutTopBeforeRelease, 0.5),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('model-section-p-21')).hitTestable(),
        findsOneWidget,
      );
      expect(modelNames, findsNothing);

      // With tap-to-expand enabled only the confirmed tap reveals the last group.
      final tap = await tester.startGesture(
        tester.getCenter(
          find.byKey(const ValueKey('model-selector-rail-stop-p-21')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(modelNames, findsNothing);
      await tap.up();
      await tester.pumpAndSettle();
      expect(find.text('p-21-m0').hitTestable(), findsOneWidget);
      expect(settings.collapsedModelSelectorGroups, contains('p-21'));

      await _dismissModelSelector(tester);
    },
  );

  testWidgets(
    'holding a stationary rail icon opens that provider before release',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final settings = await _settingsForRail(3);
      await settings.togglePinModel('p-0', 'p-0-m0');
      await settings.setModelSelectorGroupsCollapsed(['p-2'], collapsed: true);
      await settings.setMobileModelSelectorAutoExpand(true);
      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();

      final favorites = find.byKey(
        const ValueKey('model-selector-rail-stop-favorites'),
      );
      await tester.longPress(favorites);
      await tester.pumpAndSettle();
      final details = find.byType(ProviderDetailPage);
      expect(details, findsNothing);
      expect(
        tester
            .getSemantics(favorites)
            .getSemanticsData()
            .hasAction(SemanticsAction.longPress),
        isFalse,
      );

      final stop = find.byKey(const ValueKey('model-selector-rail-stop-p-2'));
      final hold = await tester.startGesture(tester.getCenter(stop));
      await tester.pump(kLongPressTimeout - const Duration(milliseconds: 50));
      expect(details, findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(details, findsOneWidget);
      final page = tester.widget<ProviderDetailPage>(details);
      expect(page.keyName, 'p-2');
      expect(page.initialTabIndex, 1);
      await hold.up();
      Navigator.of(tester.element(details)).pop();
      await tester.pumpAndSettle();
      expect(find.text('p-2-m0'), findsNothing);
      expect(
        tester
            .getSemantics(stop)
            .getSemanticsData()
            .hasAction(SemanticsAction.longPress),
        isTrue,
      );
      await _dismissModelSelector(tester);
    },
  );

  testWidgets(
    'short rail ignores blank space and enables individual semantic jumps',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final settings = await _settingsForRail(3);
      await settings.setModelSelectorGroupsCollapsed(['p-2'], collapsed: true);
      expect(settings.mobileModelSelectorAutoExpand, isFalse);
      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();

      final lastStop = find.byKey(
        const ValueKey('model-selector-rail-stop-p-2'),
      );
      final blank = Offset(
        tester.getCenter(lastStop).dx,
        tester.getBottomLeft(_modelList).dy - 18,
      );
      await tester.tapAt(blank);
      await tester.pumpAndSettle();
      expect(tester.widget<Semantics>(lastStop).properties.selected, isFalse);
      expect(
        find.byKey(const ValueKey('model-selector-rail-callout')),
        findsNothing,
      );

      final lastNode = tester.getSemantics(lastStop);
      expect(
        lastNode.getSemanticsData().hasAction(SemanticsAction.tap),
        isTrue,
      );
      tester.semantics.tap(
        find.semantics.byPredicate((node) => node.id == lastNode.id),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Semantics>(lastStop).properties.selected, isTrue);
      expect(
        find.byKey(const ValueKey('model-section-p-2')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text('p-2-m0'), findsNothing);
      await _dismissModelSelector(tester);
    },
  );

  testWidgets('opening a pinned model keeps the Favorites rail stop visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final settings = await _settingsForRail(40);
    await settings.togglePinModel('p-39', 'p-39-m0');
    await settings.setCurrentModel('p-39', 'p-39-m0');
    await _pumpModelSelector(tester, settings: settings);
    await tester.pumpAndSettle();
    final favoriteStop = find.byKey(
      const ValueKey('model-selector-rail-stop-favorites'),
    );
    expect(favoriteStop.hitTestable(), findsOneWidget);
    expect(tester.widget<Semantics>(favoriteStop).properties.selected, isTrue);
    expect(find.text('p-39-m0').hitTestable(), findsOneWidget);
    await _dismissModelSelector(tester);
  });

  testWidgets(
    'a long-pressed provider can pick a test model independently of the chat picker',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = await _settingsForRail(2);
      addTearDown(settings.dispose);
      final selections = <ModelSelection?>[];
      await _pumpModelSelector(
        tester,
        settings: settings,
        onSelected: selections.add,
      );
      await tester.pumpAndSettle();
      await tester.longPress(
        find.byKey(const ValueKey('model-selector-rail-stop-p-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Config'));
      await tester.pumpAndSettle();
      final row = find.text('Test model');
      await Scrollable.ensureVisible(tester.element(row), alignment: .5);
      await tester.pumpAndSettle();
      expect(find.text('p-1-m0').hitTestable(), findsOneWidget);

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(_modelList, findsOneWidget);
      expect(find.text('p-0-m0'), findsNothing);
      await tester.tap(find.text('p-1-m1'));
      await tester.pumpAndSettle();
      expect(find.text('p-1-m1').hitTestable(), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(selections, isEmpty);
      await tester.tap(find.text('p-0-m1'));
      await tester.pumpAndSettle();
      expect(selections.single?.modelId, 'p-0-m1');
    },
  );

  testWidgets(
    'repeated requests from the same page open only one picker',
    (tester) async {
      tester.view.physicalSize = const Size(800, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = await _settingsForRail(2);
      addTearDown(settings.dispose);
      await _pumpModelSelector(tester, settings: settings);
      final opener = find.byKey(const ValueKey('open-model-selector'));
      final duplicate = showModelSelector(tester.element(opener));
      await tester.pumpAndSettle();
      expect(_modelList, findsOneWidget);
      expect(await duplicate, isNull);
      await _reopenModelSelector(tester);
      expect(_modelList, findsOneWidget);
      Navigator.of(tester.element(_modelList)).pop();
      await tester.pumpAndSettle();
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'long-pressing a mobile provider header opens ProviderDetailPage on the Models tab',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final settings = await _settingsWithOnlyTestProviders(tester);
      await settings.togglePinModel('provider-0', 'provider-0-model-00');

      await _pumpModelSelector(tester, settings: settings);
      await tester.pumpAndSettle();

      // Long-pressing Favorites does not open provider settings.
      await tester.longPress(
        find.byKey(const ValueKey('model-section-favorites')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProviderDetailPage), findsNothing);

      // Long-pressing a provider header jumps straight to its Models tab.
      await tester.longPress(
        find.byKey(const ValueKey('model-section-provider-0')),
      );
      await tester.pumpAndSettle();

      final detailFinder = find.byType(ProviderDetailPage);
      expect(detailFinder, findsOneWidget);
      final detail = tester.widget<ProviderDetailPage>(detailFinder);
      expect(detail.keyName, 'provider-0');
      expect(detail.initialTabIndex, 1);

      Navigator.of(tester.element(detailFinder)).pop();
      await tester.pumpAndSettle();
      await _dismissModelSelector(tester);
    },
  );
}
