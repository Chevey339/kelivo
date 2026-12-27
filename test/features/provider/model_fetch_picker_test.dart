import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/core/providers/model_provider.dart';
import 'package:Kelivo/core/models/api_keys.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/model_fetch_dialog.dart';
import 'package:Kelivo/core/services/model_spec/model_list_metadata_cache.dart';
import 'package:Kelivo/core/services/model_spec/model_spec_resolver.dart';
import 'package:Kelivo/features/provider/widgets/model_fetch_picker.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/configurable_avatar.dart';
import 'package:Kelivo/theme/palettes.dart';
import 'package:Kelivo/theme/theme_factory.dart';

import '../../support/business_test_harness.dart';

const _pk = 'fetch-provider';
final _catalog = [
  ModelSpec(
    id: 'deepseek/alpha',
    displayName: 'Alpha',
    abilities: [ModelAbility.reasoning],
    contextWindow: 128000,
  ),
  ModelSpec(
    id: 'deepseek/beta',
    displayName: 'Beta',
    abilities: [ModelAbility.reasoning, ModelAbility.tool],
  ),
  ModelSpec(
    id: 'openai/gpt-4o',
    displayName: 'Camera',
    input: [Modality.text, Modality.image],
  ),
  ModelSpec(
    id: 'bge-embedding',
    displayName: 'Embedding',
    type: ModelType.embedding,
  ),
  ModelSpec(id: 'flux-image', displayName: 'Artwork', type: ModelType.image),
  ModelSpec(
    id: 'chat-art',
    displayName: 'Chat artwork',
    output: [Modality.text, Modality.image],
  ),
];

Future<SettingsProvider> _settings() async {
  final s = SettingsProvider(createBusinessTestPreferences());
  await s.loaded;
  await s.setProviderConfig(
    _pk,
    ProviderConfig(
      id: _pk,
      enabled: true,
      name: 'My provider',
      apiKey: '',
      baseUrl: 'https://api.replicate.com/v1',
      providerType: ProviderKind.openai,
      models: const ['manual-only', 'deepseek/alpha'],
    ),
  );
  return s;
}

Widget _app(SettingsProvider settings, Widget child) =>
    ChangeNotifierProvider<SettingsProvider>.value(
      value: settings,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

Future<void> _pump(
  WidgetTester tester,
  SettingsProvider settings,
  bool desktop, {
  Future<List<ModelSpec>> Function(ProviderConfig)? fetch,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = desktop
      ? const Size(1100, 840)
      : const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(
      settings,
      Center(
        child: SizedBox(
          width: desktop ? 680 : 390,
          height: 616,
          child: ModelFetchPicker(
            providerKey: _pk,
            providerDisplayName: 'My provider',
            desktop: desktop,
            fetch: fetch ?? ((_) async => _catalog),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _model(String id) => find.byKey(ValueKey('fetch-model-$id'));
Finder _chip(String id) => find.byKey(ValueKey('fetch-filter-$id'));
Finder _keyGroup(String id) => find.byKey(ValueKey(('fetch-keys', id)));
List<String> _ids(SettingsProvider s) => s.getProviderConfig(_pk).models;

class _OffscreenModel extends ModelSpec {
  _OffscreenModel({
    required super.id,
    required super.displayName,
    required this.onRead,
  });
  final VoidCallback onRead;
  @override
  bool get supportsReasoning {
    onRead();
    return super.supportsReasoning;
  }
}

void main() {
  for (final desktop in [false, true]) {
    testWidgets(
      'group filters align, count fetched routes and isolate unavailable keys desktop=$desktop',
      (tester) async {
        final settings = await _settings();
        addTearDown(settings.dispose);
        final cfg = settings
            .getProviderConfig(_pk)
            .copyWith(
              multiKeyEnabled: true,
              models: const ['saved'],
              keyGroups: const [
                ApiKeyGroup(id: 'a', name: 'Economy'),
                ApiKeyGroup(id: 'b', name: 'Team'),
                ApiKeyGroup(id: 'empty', name: 'Unused'),
                ApiKeyGroup(id: 'off', name: 'Disabled', enabled: false),
              ],
              apiKeys: [
                ApiKeyConfig.create('one', groupId: 'a'),
                ApiKeyConfig.create('two', groupId: 'b'),
              ],
            );
        await settings.setProviderConfig(_pk, cfg);
        await _pump(
          tester,
          settings,
          desktop,
          fetch: (single) async => [
            ModelSpec(id: 'shared', displayName: 'Writer'),
            if (single.apiKey == 'two')
              ModelSpec(id: 'extra', displayName: 'Extra'),
          ],
        );
        final l = AppLocalizations.of(tester.element(_chip('all')))!;
        final all = find.byKey(const ValueKey('fetch-keys-all'));
        final noKey = find.text(l.keyGroupUnavailable(l.keyGroupDefault));
        expect(tester.getTopLeft(all).dx, tester.getTopLeft(_chip('all')).dx);
        expect(tester.getSize(all).height, tester.getSize(_chip('all')).height);
        expect(noKey, findsOneWidget);
        expect(find.textContaining(l.keyGroupKept(1)), findsNothing);
        expect(_keyGroup('off'), findsNothing);
        for (final (chip, count) in [
          (all, 3),
          (_keyGroup('a'), 1),
          (_keyGroup('b'), 2),
          (_keyGroup('empty'), 0),
        ]) {
          expect(
            find.descendant(of: chip, matching: find.text('$count')),
            findsOneWidget,
          );
        }
        final search = find.byType(EditableText);
        await tester.enterText(search, 'economy');
        await tester.pumpAndSettle();
        expect(_model('shared'), findsOneWidget);
        expect(_model('shared#2'), findsNothing);
        expect(
          find.textContaining('Writer |', findRichText: true),
          findsNothing,
        );
        await tester.enterText(search, '');
        await tester.ensureVisible(_keyGroup('b'));
        await tester.pumpAndSettle();
        await tester.tap(_keyGroup('b'));
        await tester.pumpAndSettle();
        expect(noKey, findsNothing);
        expect(_model('shared'), findsNothing);
        expect(_model('shared#2'), findsOneWidget);
        expect(find.text('Team'), findsOneWidget);
        await tester.tap(find.text(l.mcpAssistantSheetSelectAll));
        await tester.pumpAndSettle();
        final saved = settings.getProviderConfig(_pk);
        expect(saved.models, unorderedEquals(['saved', 'extra', 'shared#2']));
        expect(saved.modelGroupId('shared#2'), 'b');
        expect(saved.modelGroupId('extra'), 'b');

        // An app-control edit can invalidate the active filter mid-dialog.
        await settings.setProviderConfig(
          _pk,
          saved.copyWith(
            keyGroups: const [
              ApiKeyGroup(id: 'a', name: 'Economy'),
              ApiKeyGroup(id: 'b', name: 'Team', enabled: false),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(_keyGroup('b'), findsNothing);
        expect(_model('shared#2'), findsNothing);
        expect(_model('shared'), findsOneWidget);
        expect(
          find.descendant(of: all, matching: find.text('1')),
          findsOneWidget,
        );
        await tester.tap(find.text(l.modelFetchInvertTooltip));
        await tester.pumpAndSettle();
        expect(
          _ids(settings),
          unorderedEquals(['saved', 'extra', 'shared#2', 'shared']),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'fetch selects duplicate upstream by group and auto-fills only new entries desktop=$desktop',
      (tester) async {
        final settings = await _settings();
        addTearDown(settings.dispose);
        const model = 'claude-sonnet';
        final cfg = settings
            .getProviderConfig(_pk)
            .copyWith(
              baseUrl: 'https://relay.test/v1',
              models: const [model, 'old'],
              modelOverrides: const {
                'old': {'keyGroupId': 'offline'},
              },
              multiKeyEnabled: true,
              apiKeys: [
                ApiKeyConfig.create('one'),
                ApiKeyConfig.create('two', groupId: 'sale'),
                ApiKeyConfig.create('three', groupId: 'offline'),
              ],
              keyGroups: const [
                ApiKeyGroup(id: 'sale', name: 'Economy'),
                ApiKeyGroup(id: 'offline', name: 'Offline'),
              ],
            );
        await settings.setProviderConfig(_pk, cfg);
        await (await ModelListMetadataCache.instance.startRefresh(cfg))([
          (
            id: model,
            json: {
              'supported_endpoint_types': ['openai', 'anthropic'],
            },
          ),
        ]);
        await _pump(
          tester,
          settings,
          desktop,
          fetch: (single) async {
            if (single.apiKey == 'three') throw const HttpException('503');
            return [ModelSpec(id: model, displayName: 'Sonnet')];
          },
        );
        expect(_model(model), findsOneWidget);
        expect(_model('$model#2'), findsOneWidget);
        expect(find.textContaining('model list for Offline'), findsOneWidget);
        await tester.ensureVisible(find.text('Economy').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Economy').first);
        await tester.pumpAndSettle();
        expect(_model(model), findsNothing);
        await tester.tap(_model('$model#2'));
        await tester.pumpAndSettle();
        final saved = settings.getProviderConfig(_pk);
        expect(saved.models, [model, 'old', '$model#2']);
        expect(saved.modelGroupId('$model#2'), 'sale');
        expect(saved.upstreamId('$model#2'), model);
        expect(saved.modelProtocol(model), isNull);
        expect(saved.modelProtocol('$model#2'), ChatProtocol.anthropic);
        expect(saved.modelGroupId('old'), 'offline');
        AppSnackBarManager().activeToasts.first.notification.onAction!();
        AppSnackBarManager().dismissAll();
        await tester.pumpAndSettle();
        expect(
          settings.getProviderConfig(_pk).modelProtocol('$model#2'),
          isNull,
        );
        expect(
          settings.getProviderConfig(_pk).modelGroupId('$model#2'),
          'sale',
        );
        await tester.tap(_model('$model#2'));
        await tester.pumpAndSettle();
        expect(_ids(settings), [model, 'old']);
      },
    );
  }

  testWidgets('missing keys report the enabled group with saved models', (
    tester,
  ) async {
    final settings = await _settings();
    addTearDown(settings.dispose);
    await settings.setProviderConfig(
      _pk,
      settings
          .getProviderConfig(_pk)
          .copyWith(
            multiKeyEnabled: true,
            models: const ['saved'],
            modelOverrides: const {
              'saved': {'keyGroupId': 'team'},
            },
            keyGroups: const [
              ApiKeyGroup(enabled: false),
              ApiKeyGroup(id: 'team', name: 'Team'),
            ],
            apiKeys: [
              ApiKeyConfig.create(
                'one',
                groupId: 'team',
              ).copyWith(isEnabled: false),
            ],
          ),
    );
    await _pump(tester, settings, true);
    final l = AppLocalizations.of(tester.element(_chip('all')))!;
    expect(find.text(l.keyGroupUnavailable('Team')), findsOneWidget);
    expect(find.textContaining(l.keyGroupDefault), findsNothing);
    expect(find.byKey(const ValueKey('fetch-keys-all')), findsNothing);
  });

  testWidgets('an external alias cannot be removed by a stale group row', (
    tester,
  ) async {
    final settings = await _settings();
    addTearDown(settings.dispose);
    final cfg = settings
        .getProviderConfig(_pk)
        .copyWith(
          models: const ['m'],
          multiKeyEnabled: true,
          keyGroups: const [ApiKeyGroup(id: 'b', name: 'B')],
          apiKeys: [
            ApiKeyConfig.create('a'),
            ApiKeyConfig.create('b', groupId: 'b'),
          ],
        );
    await settings.setProviderConfig(_pk, cfg);
    await _pump(
      tester,
      settings,
      true,
      fetch: (_) async => [ModelSpec(id: 'm', displayName: 'M')],
    );
    expect(_model('m#2'), findsOneWidget);
    await settings.setProviderConfig(
      _pk,
      cfg.copyWith(
        models: const ['m', 'm#2'],
        modelOverrides: const {
          'm#2': {'apiModelId': 'external'},
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_model('m#3'));
    await tester.pumpAndSettle();
    expect(_ids(settings), ['m', 'm#2', 'm#3']);
    expect(settings.getProviderConfig(_pk).modelGroupId('m#3'), 'b');
  });

  testWidgets('the first fetch can add to an unpersisted built-in preset', (
    tester,
  ) async {
    final settings = await _settings();
    addTearDown(settings.dispose);
    const key = 'OpenRouter';
    if (settings.providerConfigs.containsKey(key)) {
      await settings.removeProviderConfig(key);
    }
    expect(settings.providerConfigs.containsKey(key), isFalse);
    await tester.pumpWidget(
      _app(
        settings,
        ModelFetchPicker(
          providerKey: key,
          providerDisplayName: key,
          desktop: true,
          fetch: (_) async => [ModelSpec(id: 'new-model', displayName: 'New')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_model('new-model'));
    await tester.pumpAndSettle();
    expect(settings.getProviderConfig(key).models, contains('new-model'));
  });

  for (final native in [true, false]) {
    testWidgets(
      'the vision filter uses ModelScope reference settings on a ${native ? "native host" : "relay"}',
      (tester) async {
        final settings = await _settings();
        addTearDown(settings.dispose);
        const textOnly = 'Tongyi-MAI/Z-Image';
        const multi = 'black-forest-labs/FLUX.2-klein-9B';
        const h3 = 'MiniMax/MiniMax-H3-Image';
        const manual = 'community/custom-image';
        const withFrame = 'MiniMax/MiniMax-H3';
        const withoutFrame = 'Lightricks/LTX-2.3';
        const images = [textOnly, multi, h3, manual];
        const videos = [withFrame, withoutFrame];
        final cfg = settings
            .getProviderConfig(_pk)
            .copyWith(
              baseUrl: native
                  ? 'https://api-inference.modelscope.cn/v1'
                  : 'https://relay.test/v1',
              modelOverrides: {
                for (final id in images)
                  id: {
                    'type': 'image',
                    'media': {
                      if (!native) 'protocol': 'modelScopeImage',
                      if (id == manual) 'maxReferences': 2,
                    },
                  },
                for (final id in videos)
                  id: {
                    'input': ['text', if (id == withoutFrame) 'image'],
                    'media': {
                      if (!native) 'protocol': 'modelScopeVideo',
                      if (id == withoutFrame) 'firstFrame': false,
                    },
                  },
              },
            );
        await settings.setProviderConfig(_pk, cfg);
        await _pump(
          tester,
          settings,
          true,
          fetch: (cfg) async => [
            for (final id in [...images, ...videos])
              ModelSpecResolver.instance.spec(cfg, id),
          ],
        );
        await tester.ensureVisible(_chip('vision'));
        await tester.tap(_chip('vision'));
        await tester.pumpAndSettle();
        expect(_model(multi), findsOneWidget);
        expect(_model(manual), findsOneWidget);
        expect(_model(withFrame), findsOneWidget);
        expect(_model(withoutFrame), findsNothing);
        expect(_model(textOnly), findsNothing);
        expect(_model(h3), findsNothing);
      },
    );
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
    final desktop = platform == TargetPlatform.macOS;
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'model toggles keep the panel surface stable on $platform in $mode',
        (tester) async {
          final settings = await _settings();
          addTearDown(settings.dispose);
          final palette = ThemePalettes.defaultPalette;
          final panelColor = mode == ThemeMode.dark
              ? const Color(0xff1e1e20)
              : Colors.white;
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = desktop
              ? const Size(1100, 840)
              : const Size(390, 844);
          addTearDown(tester.view.reset);
          var fetches = 0;
          final picker = Center(
            child: SizedBox(
              width: desktop ? 680 : 390,
              height: 616,
              child: ModelFetchPicker(
                providerKey: _pk,
                providerDisplayName: 'My provider',
                desktop: desktop,
                fetch: (_) async {
                  fetches++;
                  return _catalog;
                },
              ),
            ),
          );
          Widget app(VisualDensity density) =>
              ChangeNotifierProvider<SettingsProvider>.value(
                value: settings,
                child: Consumer<SettingsProvider>(
                  child: Scaffold(body: picker),
                  builder: (_, _, child) => MaterialApp(
                    theme: buildLightThemeForScheme(
                      palette.light,
                    ).copyWith(visualDensity: density),
                    darkTheme: buildDarkThemeForScheme(
                      palette.dark,
                    ).copyWith(visualDensity: density),
                    themeMode: mode,
                    localizationsDelegates:
                        AppLocalizations.localizationsDelegates,
                    supportedLocales: AppLocalizations.supportedLocales,
                    home: child,
                  ),
                ),
              );
          await tester.pumpWidget(app(VisualDensity.standard));
          await tester.pumpAndSettle();
          final panel = find
              .descendant(
                of: find.byType(ModelFetchPicker),
                matching: find.byType(Material),
              )
              .first;
          final row = _model('deepseek/beta');
          final originalRow = tester.element(row);
          Future<void> toggleAndCheck(bool added) async {
            await tester.tap(
              row,
              kind: desktop ? PointerDeviceKind.mouse : PointerDeviceKind.touch,
            );
            await tester.pump();
            expect(_ids(settings).contains('deepseek/beta'), added);
            for (
              var elapsed = 0;
              elapsed < kThemeAnimationDuration.inMilliseconds;
              elapsed += 5
            ) {
              await tester.pump(const Duration(milliseconds: 5));
              expect(
                tester.widget<Material>(panel).color!.toARGB32(),
                panelColor.toARGB32(),
              );
            }
          }

          await toggleAndCheck(true);
          // A real theme transition may already be running when the next tap arrives.
          await tester.pumpWidget(app(VisualDensity.compact));
          await toggleAndCheck(false);
          expect(tester.element(row), same(originalRow));
          expect(fetches, 1);
        },
        variant: TargetPlatformVariant.only(platform),
      );
    }

    testWidgets(
      'row, group and filtered bulk edits are immediate on $platform',
      (tester) async {
        final settings = await _settings();
        await _pump(tester, settings, desktop);
        final l = AppLocalizations.of(tester.element(_chip('all')))!;
        final search = find.byType(EditableText);
        await tester.enterText(search, 'deepseek/');
        await tester.pumpAndSettle();
        expect(find.text(l.modelFetchFilteredSummary(1, 2)), findsOneWidget);
        await tester.tap(_model('deepseek/beta'));
        await tester.pumpAndSettle();
        expect(
          _ids(settings),
          containsAll(['manual-only', 'deepseek/alpha', 'deepseek/beta']),
        );
        await tester.tap(find.text(l.providerDetailPageRemoveGroupTooltip));
        await tester.pumpAndSettle();
        expect(_ids(settings), ['manual-only']);
        await tester.tap(find.text(l.mcpAssistantSheetSelectAll));
        await tester.pumpAndSettle();
        expect(
          _ids(settings),
          containsAll(['deepseek/alpha', 'deepseek/beta']),
        );
        await tester.tap(_model('deepseek/alpha'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.modelFetchInvertTooltip));
        await tester.pumpAndSettle();
        expect(_ids(settings), ['manual-only', 'deepseek/alpha']);
        await tester.tap(_chip('added'));
        await tester.pumpAndSettle();
        expect(_model('deepseek/beta'), findsNothing);
        await tester.tap(find.text(l.modelFetchRemoveAll));
        await tester.pumpAndSettle();
        expect(_ids(settings), ['manual-only']);
        expect(find.text(l.modelSelectSheetNoMatches), findsOneWidget);
        await tester.tap(find.text(l.modelSelectSheetResetFilters));
        await tester.pumpAndSettle();
        expect(_model('deepseek/beta'), findsOneWidget);
        await tester.ensureVisible(_chip('vision'));
        await tester.tap(_chip('vision'));
        await tester.pumpAndSettle();
        expect(_model('openai/gpt-4o'), findsOneWidget);
        expect(_model('deepseek/beta'), findsNothing);
        await tester.ensureVisible(_chip('embedding'));
        await tester.tap(_chip('embedding'));
        await tester.pumpAndSettle();
        expect(_model('bge-embedding'), findsOneWidget);
        await tester.ensureVisible(_chip('image'));
        await tester.tap(_chip('image'));
        await tester.pumpAndSettle();
        expect(_model('flux-image'), findsOneWidget);
        expect(_model('chat-art'), findsOneWidget);
        expect(_model('openai/gpt-4o'), findsNothing);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'video and decision filters use the fetched output on $platform',
      (tester) async {
        final settings = await _settings();
        final cfg = settings
            .getProviderConfig(_pk)
            .copyWith(
              baseUrl: 'https://tokendance.space/gateway/v1',
              modelOverrides: const {
                'clip-reader': {
                  'input': ['text', 'video'],
                },
              },
            );
        await settings.setProviderConfig(_pk, cfg);
        const rows = <ModelListRow>[
          (
            id: 'minimax-h3-max',
            json: {
              'supported_protocols': ['minimax:video_generation_v2'],
            },
          ),
          (
            id: 'kling-effects',
            json: {
              'supported_protocols': ['kling:video-effects'],
            },
          ),
          (
            id: 'clip-reader',
            json: {
              'supported_protocols': ['openai:chat-completions'],
            },
          ),
          (
            id: 'bocha-jev-v1',
            json: {
              'supported_protocols': ['typesafe:systemone'],
            },
          ),
          (
            id: 'ateve-jev-v1',
            json: {
              'supported_protocols': ['typesafe:systemone'],
            },
          ),
          (
            id: 'typesafe/jev-router',
            json: {
              'supported_protocols': ['openai:chat-completions'],
            },
          ),
        ];
        await _pump(
          tester,
          settings,
          desktop,
          fetch: (provider) async {
            final resolver = ModelSpecResolver.instance;
            await (await resolver.startModelListRefresh(provider))(rows);
            return [for (final row in rows) resolver.spec(provider, row.id)];
          },
        );
        final l = AppLocalizations.of(tester.element(_chip('all')))!;
        Finder count(String chip, String label) =>
            find.descendant(of: _chip(chip), matching: find.text(label));
        expect(count('video', '2'), findsOneWidget);
        expect(count('decision', '2'), findsOneWidget);
        if (!desktop) {
          final strip = find.ancestor(
            of: _chip('all'),
            matching: find.byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
            ),
          );
          await tester.dragUntilVisible(
            _chip('decision').hitTestable(),
            strip,
            const Offset(-180, 0),
          );
          await tester.pumpAndSettle();
        }
        expect(_chip('decision').hitTestable(), findsOneWidget);
        await tester.tap(_chip('video'));
        await tester.pumpAndSettle();
        expect(_model('minimax-h3-max'), findsOneWidget);
        expect(_model('kling-effects'), findsOneWidget);
        expect(_model('clip-reader'), findsNothing);
        await tester.tap(find.text(l.mcpAssistantSheetSelectAll));
        await tester.pumpAndSettle();
        await tester.tap(_chip('decision'));
        await tester.pumpAndSettle();
        expect(_model('bocha-jev-v1'), findsOneWidget);
        expect(_model('ateve-jev-v1'), findsOneWidget);
        expect(_model('typesafe/jev-router'), findsNothing);
        await tester.enterText(find.byType(EditableText), 'ateve');
        await tester.pumpAndSettle();
        expect(count('decision', '1'), findsOneWidget);
        expect(count('video', '0'), findsOneWidget);
        await tester.tap(find.text(l.modelFetchInvertTooltip));
        await tester.pumpAndSettle();
        expect(_ids(settings).toSet(), {
          'manual-only',
          'deepseek/alpha',
          'minimax-h3-max',
          'kling-effects',
          'ateve-jev-v1',
        });
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'free model groups keep separate icons and batch actions on $platform',
      (tester) async {
        final settings = await _settings();
        addTearDown(settings.dispose);
        const free = 'nvidia/nemotron-3.5-lightning:free';
        const other = 'meta/custom:free';
        await _pump(
          tester,
          settings,
          desktop,
          fetch: (_) async => [
            for (final id in [free, 'nvidia/nemotron-3.5-super-vl', other])
              ModelSpec(id: id, displayName: id),
          ],
        );
        final l = AppLocalizations.of(tester.element(_chip('all')))!;
        await tester.enterText(find.byType(EditableText), 'free');
        await tester.pumpAndSettle();
        Finder group(String name) => find.byKey(ValueKey(('group', name)));
        expect(
          find.descendant(
            of: group(l.providerDetailPageOtherModelsGroupTitle),
            matching: find.byIcon(LucideIcons.boxes),
          ),
          findsOneWidget,
        );
        final avatar = tester.widget<ConfigurableAvatar>(
          find.descendant(
            of: _model(other),
            matching: find.byType(ConfigurableAvatar),
          ),
        );
        expect(avatar.fallbackAsset, 'assets/icons/meta-color.svg');
        final before = _ids(settings).toSet();
        await tester.tap(
          find.descendant(
            of: group('NVIDIA'),
            matching: find.text(l.providerDetailPageAddGroupTooltip),
          ),
        );
        await tester.pumpAndSettle();
        expect(_ids(settings).toSet(), {...before, free});
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'brand groups fold and expand without changing selections on $platform',
      (tester) async {
        final settings = await _settings();
        await _pump(tester, settings, desktop);
        final l = AppLocalizations.of(tester.element(_chip('all')))!;
        final group = find.byKey(const ValueKey('fetch-group-DeepSeek'));
        final before = _ids(settings).toList();
        await tester.tap(group);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 55));
        expect(_model('deepseek/alpha'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(_model('deepseek/alpha'), findsNothing);
        await tester.tap(find.byTooltip(l.modelSelectSheetCollapseAll));
        await tester.pumpAndSettle();
        expect(_model('openai/gpt-4o'), findsNothing);
        await tester.tap(find.byTooltip(l.modelSelectSheetExpandAll));
        await tester.pumpAndSettle();
        expect(_model('deepseek/beta'), findsOneWidget);
        expect(_ids(settings), before);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'long names and API IDs fit a narrow $platform catalog at large text',
      (tester) async {
        final settings = await _settings();
        final longName = 'DeepSeek ${'extended-context-' * 5}revision-B';
        final longId = 'deepseek/${'1234567890' * 9}release-A';
        tester.platformDispatcher.localeTestValue = const Locale('ru');
        tester.platformDispatcher.textScaleFactorTestValue = 1.8;
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          settings,
          desktop,
          fetch: (_) async => [
            ModelSpec(
              id: longId,
              displayName: longName,
              input: [Modality.text, Modality.image],
              abilities: [ModelAbility.tool, ModelAbility.reasoning],
              contextWindow: 1000000,
            ),
          ],
        );
        tester.view.physicalSize = const Size(320, 660);
        await tester.pumpAndSettle();
        final tile = _model(longId);
        final paragraphs = tester.renderObjectList<RenderParagraph>(
          find.descendant(of: tile, matching: find.byType(RichText)),
        );
        for (final label in [longName, longId]) {
          final paragraph = paragraphs.firstWhere(
            (p) => p.text.toPlainText().contains(label),
          );
          final end =
              paragraph.text.toPlainText().indexOf(label) + label.length;
          final suffix = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: end - 1, extentOffset: end),
          );
          expect(suffix, isNotEmpty);
          expect(
            suffix.last.bottom,
            lessThanOrEqualTo(paragraph.size.height + 1),
          );
        }
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets('provider entry opens the native fetch surface on $platform', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = desktop
          ? const Size(1280, 800)
          : const Size(390, 844);
      addTearDown(tester.view.reset);
      final settings = await _settings();
      await tester.pumpWidget(
        _app(
          settings,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => desktop
                  ? showModelFetchDialog(
                      context,
                      providerKey: _pk,
                      providerDisplayName: 'My provider',
                    )
                  : showModelFetchSheet(
                      context,
                      providerKey: _pk,
                      providerDisplayName: 'My provider',
                    ),
              child: const Text('Open fetch'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open fetch'));
      await tester.pumpAndSettle();
      final picker = find.byType(ModelFetchPicker);
      expect(
        tester.getSize(picker).height,
        closeTo(desktop ? 616 : 844 * .74, .1),
      );
      expect(find.byType(BottomSheet), desktop ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('model-fetch-list')), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'no-match');
      await tester.pumpAndSettle();
      if (desktop) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(ModelFetchPicker), findsOneWidget);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          '',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
      }
      await tester.pumpAndSettle();
      expect(picker, findsNothing);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets(
    'request failures can retry, refresh and dismiss during a request',
    (tester) async {
      final settings = await _settings();
      var calls = 0;
      final pending = Completer<List<ModelSpec>>();
      await _pump(
        tester,
        settings,
        false,
        fetch: (_) async {
          calls++;
          if (calls == 1) {
            throw const HttpException('HTTP 401 Unauthorized · GET /v1/models');
          }
          if (calls == 2) return _catalog;
          return pending.future;
        },
      );
      final l = AppLocalizations.of(tester.element(_chip('all')))!;
      expect(find.text(l.modelFetchFailed), findsOneWidget);
      expect(find.textContaining('HTTP 401'), findsOneWidget);
      expect(calls, 1);
      await tester.tap(find.text(l.modelFetchRefresh));
      await tester.pumpAndSettle();
      expect(_model('deepseek/alpha'), findsOneWidget);
      expect(calls, 2);
      await tester.tap(find.byTooltip(l.modelFetchRefresh));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      pending.complete(_catalog);
      await tester.pump();
      expect(calls, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop keyboard selects offscreen models in a large lazy catalog',
    (tester) async {
      final settings = await _settings();
      var reads = 0;
      final models = [
        for (var i = 0; i < 999; i++)
          ModelSpec(id: 'deepseek/model-$i', displayName: 'Series model $i'),
        _OffscreenModel(
          id: 'deepseek/model-999',
          displayName: 'Series model 999',
          onRead: () => reads++,
        ),
      ];
      await _pump(tester, settings, true, fetch: (_) async => models);
      expect(find.byType(ConfigurableAvatar).evaluate().length, lessThan(80));
      final initialReads = reads;
      expect(initialReads, greaterThan(0));
      final group = find.byKey(const ValueKey('fetch-group-DeepSeek'));
      await tester.tap(group);
      await tester.pumpAndSettle();
      await tester.tap(group);
      await tester.pumpAndSettle();
      expect(
        reads,
        initialReads,
        reason: 'Folding does not change filter counts',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(_model('deepseek/model-999').hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_ids(settings), contains('deepseek/model-999'));
      await tester.enterText(find.byType(EditableText), 'model-712');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_ids(settings), contains('deepseek/model-712'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(_model('deepseek/model-712'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'holding Enter only changes one filtered model and Tab can leave that filter',
    (tester) async {
      final settings = await _settings();
      await _pump(tester, settings, true);
      await tester.tap(_chip('notAdded'));
      await tester.pumpAndSettle();
      final before = _ids(settings).toSet();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_ids(settings).toSet().difference(before), hasLength(1));
      final search = tester.widget<EditableText>(find.byType(EditableText));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(search.focusNode.hasPrimaryFocus, isFalse);
      // The filtered rows and the set targeted by bulk actions are unchanged.
      expect(_model('deepseek/alpha'), findsNothing);
      expect(_model('bge-embedding'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'desktop errors allow Tab traversal and Enter to retry from search',
    (tester) async {
      final settings = await _settings();
      var calls = 0;
      await _pump(
        tester,
        settings,
        true,
        fetch: (_) async {
          if (++calls == 1) throw const HttpException('catalog unavailable');
          return _catalog;
        },
      );
      final search = tester.widget<EditableText>(find.byType(EditableText));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(search.focusNode.hasPrimaryFocus, isFalse);
      search.focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(_model('deepseek/beta'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets(
    'keyboard bulk actions keep their search and activate once per press',
    (tester) async {
      final settings = await _settings();
      await _pump(tester, settings, true);
      final l = AppLocalizations.of(tester.element(_chip('all')))!;
      await tester.enterText(find.byType(EditableText), 'deepseek/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      final invert = find.text(l.modelFetchInvertTooltip);
      bool invertFocused() => Focus.of(tester.element(invert)).hasPrimaryFocus;
      for (var i = 0; i < 15 && !invertFocused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(invertFocused(), isTrue);
      for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
        await tester.sendKeyDownEvent(key);
        await tester.pumpAndSettle();
        final expected = key == LogicalKeyboardKey.enter
            ? 'deepseek/beta'
            : 'deepseek/alpha';
        expect(_ids(settings).toSet(), {'manual-only', expected});
        await tester.sendKeyRepeatEvent(key);
        await tester.sendKeyUpEvent(key);
        await tester.pumpAndSettle();
        expect(_ids(settings).toSet(), {'manual-only', expected});
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
