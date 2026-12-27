import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/desktop/desktop_settings_page.dart';
import 'package:Kelivo/desktop/add_provider_dialog.dart';
import 'package:Kelivo/features/provider/pages/provider_detail_page.dart';
import 'package:Kelivo/features/provider/widgets/add_provider_sheet.dart';
import 'package:Kelivo/features/provider/widgets/provider_base_url_field.dart';
import 'package:Kelivo/features/provider/widgets/provider_input_row.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import '../../support/business_test_harness.dart';

Future<SettingsProvider> mount(
  WidgetTester tester,
  bool desktop, {
  String key = 'Relay',
  bool adding = false,
  ProviderKind kind = ProviderKind.openai,
  bool responses = false,
  ValueNotifier<String>? selectedProvider,
}) async {
  tester.view.physicalSize = desktop
      ? const Size(1100, 900)
      : const Size(393, 852);
  tester.view.devicePixelRatio = 1;
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
  });
  await settings.setProviderConfig(
    key,
    ProviderConfig(
      id: key,
      enabled: true,
      name: key,
      apiKey: 'test-key',
      baseUrl: 'https://saved.example.com',
      providerType: kind,
      useResponseApi: responses,
      chatPath: '/chat/completions',
      models: ['test-model'],
    ),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        ChangeNotifierProvider<AssistantProvider>(
          create: (_) =>
              AssistantProvider(preferences: createBusinessTestPreferences()),
        ),
        ChangeNotifierProvider<ChatService>(create: (_) => ChatService()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        builder: (context, child) => AppSnackBarOverlay(child: child!),
        home: adding
            ? Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () {
                      if (desktop) {
                        showDesktopAddProviderDialog(context);
                      } else {
                        showAddProviderSheet(context);
                      }
                    },
                    child: const Text('Open add'),
                  ),
                ),
              )
            : desktop
            ? Scaffold(
                body: selectedProvider == null
                    ? DesktopProviderDetailPane(
                        providerKey: key,
                        displayName: key,
                      )
                    : ValueListenableBuilder<String>(
                        valueListenable: selectedProvider,
                        builder: (_, key, _) => key.isEmpty
                            ? const SizedBox()
                            : DesktopProviderDetailPane(
                                providerKey: key,
                                displayName: key,
                              ),
                      ),
              )
            : ProviderDetailPage(keyName: key, displayName: key),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    AppSnackBarManager().dismissAll();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  if (adding) {
    await tester.tap(find.text('Open add'));
    await tester.pumpAndSettle();
  }
  return settings;
}

Finder get baseField => find
    .descendant(
      of: find.byType(ProviderBaseUrlField),
      matching: find.byType(TextField),
    )
    .first;
Future<void> edit(WidgetTester tester, String value) async {
  await Scrollable.ensureVisible(tester.element(baseField), alignment: .45);
  await tester.enterText(baseField, value);
  await tester.pumpAndSettle();
}

Future<void> blur(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

String value(WidgetTester tester) =>
    tester.widget<TextField>(baseField).controller!.text;

Finder providerField(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is ProviderInputRow && widget.label == label,
  ),
  matching: find.byType(TextField),
);

Future<void> expectInputConfiguration(
  WidgetTester tester,
  Finder field, {
  required bool enableSuggestions,
  bool obscureText = false,
  TextInputType keyboardType = TextInputType.text,
}) async {
  await tester.ensureVisible(field);
  await tester.showKeyboard(field);
  await tester.pumpAndSettle();
  // Check the platform-channel contract used by Android to select the IME.
  expect(
    tester.testTextInput.setClientArgs,
    allOf(
      containsPair('enableSuggestions', enableSuggestions),
      containsPair('obscureText', obscureText),
      containsPair('autocorrect', false),
      containsPair('inputType', keyboardType.toJson()),
    ),
  );
}

void formTest(String description, WidgetTesterCallback callback) {
  testWidgets(description, (tester) async {
    try {
      await callback(tester);
    } finally {
      AppSnackBarManager().dismissAll();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }
  });
}

void main() {
  formTest('mobile ordinary provider fields use normal input', (tester) async {
    await mount(tester, false);
    expect(
      find.textContaining('/images/generations', findRichText: true),
      findsNothing,
    );
    await tester.tap(find.text('Relay'));
    await tester.pumpAndSettle();
    await expectInputConfiguration(
      tester,
      find.byKey(const ValueKey('provider-name')),
      enableSuggestions: true,
    );
    await expectInputConfiguration(
      tester,
      baseField,
      enableSuggestions: true,
      keyboardType: TextInputType.url,
    );
    await expectInputConfiguration(
      tester,
      providerField('API Path'),
      enableSuggestions: true,
    );
  });

  for (final kind in ['OpenAI', 'Google', 'Claude']) {
    formTest('mobile $kind add form separates normal and API key input', (
      tester,
    ) async {
      await mount(tester, false, adding: true);
      if (kind != 'OpenAI') {
        await tester.tap(find.text(kind).first);
        await tester.pumpAndSettle();
      }
      await expectInputConfiguration(
        tester,
        providerField('API Key'),
        enableSuggestions: false,
      );
      await expectInputConfiguration(
        tester,
        providerField('Name'),
        enableSuggestions: true,
      );
      await expectInputConfiguration(
        tester,
        baseField,
        enableSuggestions: true,
        keyboardType: TextInputType.url,
      );
      if (kind == 'OpenAI') {
        await expectInputConfiguration(
          tester,
          providerField('API Path'),
          enableSuggestions: true,
        );
      }
    });
  }

  for (final adding in [false, true]) {
    formTest(
      'mobile Google Vertex toggle refreshes input configuration with adding=$adding',
      (tester) async {
        await mount(tester, false, adding: adding, kind: ProviderKind.google);
        if (adding) {
          await tester.tap(find.text('Google').first);
        } else {
          await Scrollable.ensureVisible(
            tester.element(find.byTooltip('Show')),
            alignment: .45,
          );
          await tester.tap(find.byTooltip('Show'));
        }
        await tester.pumpAndSettle();
        await expectInputConfiguration(
          tester,
          providerField('API Key'),
          enableSuggestions: false,
        );
        final vertexSwitch = find.descendant(
          of: find
              .ancestor(of: find.text('Vertex AI'), matching: find.byType(Row))
              .first,
          matching: find.byType(IosSwitch),
        );
        Future<void> toggleVertex() async {
          await Scrollable.ensureVisible(
            tester.element(vertexSwitch),
            alignment: 0.5,
          );
          await tester.pumpAndSettle();
          expect(vertexSwitch.hitTestable(), findsOneWidget);
          await tester.tap(vertexSwitch);
          await tester.pumpAndSettle();
        }

        await toggleVertex();
        await expectInputConfiguration(
          tester,
          providerField('Location'),
          enableSuggestions: true,
        );
        await toggleVertex();
        await expectInputConfiguration(
          tester,
          providerField('API Key'),
          enableSuggestions: false,
        );
      },
    );
  }

  formTest(
    'mobile commits a focused URL before changing protocol or hiding it',
    (tester) async {
      final settings = await mount(tester, false);
      Future<void> tap(Finder target) async {
        await Scrollable.ensureVisible(tester.element(target), alignment: .5);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await edit(tester, 'https://new.example.com/responses');
      await tap(find.text('Gemini'));
      final saved = settings.getProviderConfig('Relay');
      expect(saved.kind, ProviderKind.google);
      expect(saved.baseUrl, 'https://new.example.com/v1');
      expect(saved.chatPath, '/responses');
      expect(tester.widget<TextField>(baseField).focusNode!.hasFocus, isFalse);

      await edit(tester, 'https://other.example.com/v1beta');
      await tap(
        find.byWidgetPredicate(
          (w) => w is IosSwitch && w.semanticLabel == 'Vertex AI',
        ),
      );
      expect(find.byType(ProviderBaseUrlField), findsNothing);
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://other.example.com/v1beta',
      );
      await tap(find.text('OpenAI'));
      await edit(tester, 'https://final.example.com/v1');
      await tap(find.text('Gemini'));
      expect(find.byType(ProviderBaseUrlField), findsNothing);
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://final.example.com/v1',
      );
    },
  );

  for (final swipe in [false, true]) {
    formTest('mobile saves the URL before opening models with swipe=$swipe', (
      tester,
    ) async {
      final settings = await mount(tester, false);
      await edit(tester, 'https://edited.example.com/v3');
      if (swipe) {
        await tester.dragFrom(
          tester.getTopRight(find.byType(PageView)) + const Offset(-8, 95),
          const Offset(-380, 0),
        );
      } else {
        await tester.tap(find.text('Models').last);
      }
      await tester.pumpAndSettle();
      expect(
        tester.widget<PageView>(find.byType(PageView)).controller!.page,
        1,
      );
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://edited.example.com/v3',
      );
      expect(
        find.byKey(const ValueKey('model-test-model')).hitTestable(),
        findsOneWidget,
      );
    });
  }
  formTest('mobile model tab keeps auto-version undo usable', (tester) async {
    final settings = await mount(tester, false);
    await edit(tester, 'https://edited.example.com');
    await tester.tap(find.text('Models').last);
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://edited.example.com/v1',
    );
    AppSnackBarManager().activeToasts.first.notification.onAction!();
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://edited.example.com',
    );
    expect(settings.getProviderConfig('Relay').autoVersionDisabled, isTrue);
  });

  formTest('closing desktop pane saves its focused URL draft', (tester) async {
    final settings = await mount(tester, true);
    await edit(tester, 'https://edited.example.com/v3');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://edited.example.com/v3',
    );
  });
  formTest('leaving the desktop pane normalizes and preserves undo', (
    tester,
  ) async {
    final selected = ValueNotifier('Relay');
    addTearDown(selected.dispose);
    final settings = await mount(tester, true, selectedProvider: selected);
    await edit(tester, 'https://edited.example.com');
    selected.value = '';
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://edited.example.com/v1',
    );
    AppSnackBarManager().activeToasts.first.notification.onAction!();
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://edited.example.com',
    );
    expect(settings.getProviderConfig('Relay').autoVersionDisabled, isTrue);
  });
  formTest('disposing an invalid desktop draft preserves the saved URL', (
    tester,
  ) async {
    final settings = await mount(tester, true);
    await edit(tester, '');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('Relay').baseUrl,
      'https://saved.example.com',
    );
  });
  formTest('desktop path saves final IME composition on blur', (tester) async {
    final settings = await mount(tester, true);
    final row = find.byWidgetPredicate(
      (w) => w is ProviderInputRow && w.label == 'API Path',
    );
    final field = find.descendant(of: row, matching: find.byType(TextField));
    await tester.ensureVisible(field);
    await tester.showKeyboard(field);
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '/special/chat',
        selection: TextSelection.collapsed(offset: 13),
        composing: TextRange(start: 0, end: 13),
      ),
    );
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '/special/chat',
        selection: TextSelection.collapsed(offset: 13),
      ),
    );
    await tester.pump();
    await blur(tester);
    expect(settings.getProviderConfig('Relay').chatPath, '/special/chat');
  });

  formTest(
    'desktop switching provider commits its draft without affecting the next provider',
    (tester) async {
      final selected = ValueNotifier('Relay');
      addTearDown(selected.dispose);
      final settings = await mount(tester, true, selectedProvider: selected);
      await settings.setProviderConfig(
        'Other',
        settings
            .getProviderConfig('Relay')
            .copyWith(id: 'Other', baseUrl: 'https://other.example.com/v3'),
      );
      await edit(tester, 'https://edited.example.com');
      selected.value = 'Other';
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://edited.example.com/v1',
      );
      expect(value(tester), 'https://other.example.com/v3');
      AppSnackBarManager().activeToasts.first.notification.onAction!();
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://edited.example.com',
      );
      expect(value(tester), 'https://other.example.com/v3');
      expect(tester.takeException(), isNull);
    },
  );
  formTest(
    'mobile returning from detail commits the draft and leaves undo usable',
    (tester) async {
      final settings = await mount(tester, false);
      final navigator = Navigator.of(tester.element(baseField));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const ProviderDetailPage(keyName: 'Relay', displayName: 'Relay'),
        ),
      );
      await tester.pumpAndSettle();
      await edit(tester, 'https://edited.example.com');
      navigator.pop();
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://edited.example.com/v1',
      );
      AppSnackBarManager().activeToasts.first.notification.onAction!();
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('Relay').baseUrl,
        'https://edited.example.com',
      );
      expect(tester.takeException(), isNull);
    },
  );
  formTest('mobile keyboard leaves the field and helper visible', (
    tester,
  ) async {
    await mount(tester, false);
    await edit(tester, 'https://api.example.com');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final helper = find.text(
      'No version in URL; /v1 will be added when you leave the field',
    );
    expect(tester.getBottomRight(helper).dy, lessThanOrEqualTo(552));
    expect(tester.takeException(), isNull);
    await blur(tester);
  });
  for (final desktop in [false, true]) {
    final platform = desktop ? 'desktop' : 'mobile';
    formTest('$platform adds an independent llama.cpp profile', (tester) async {
      final settings = await mount(tester, desktop, adding: true);
      final tab = find.text('llama.cpp').first;
      await tester.ensureVisible(tab);
      await tester.tap(tab);
      await tester.pumpAndSettle();
      expect(find.text('API Path'), findsNothing);
      final l = AppLocalizations.of(tester.element(baseField))!;
      final name = providerField(l.addProviderSheetNameLabel);
      await tester.enterText(name, 'Local lab');
      expect(
        tester
            .widget<TextField>(
              providerField(l.searchServicesDialogApiKeyOptional),
            )
            .obscureText,
        isTrue,
      );
      await edit(tester, 'http://[::1]:8099/relay/v1/chat/completions');
      await blur(tester);
      final add = find.text('Add').last;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      final config = settings.getProviderConfig(settings.providersOrder.first);
      expect(config.name, 'Local lab');
      expect(config.kind, ProviderKind.openai);
      expect(config.isLlamaCpp, isTrue);
      expect(config.baseUrl, 'http://[::1]:8099/relay/v1');
      expect(config.apiKey, isEmpty);
      expect(config.useResponseApi, isFalse);
      await settings.removeProviderConfig(config.id);
    });

    formTest(
      '$platform edits a llama.cpp endpoint without accepting URL credentials',
      (tester) async {
        final settings = await mount(tester, desktop);
        final config = settings.getProviderConfig('Relay');
        await settings.setProviderConfig(
          'Relay',
          config.copyWith(llamaCpp: true, enabled: false),
        );
        await tester.pumpAndSettle();
        expect(find.text('API Path'), findsNothing);
        await edit(tester, 'http://name:password@server:8080');
        await blur(tester);
        expect(settings.getProviderConfig('Relay').baseUrl, config.baseUrl);
        await edit(tester, 'http://localhost:9000/prefix/');
        await blur(tester);
        final updated = settings.getProviderConfig('Relay');
        expect(updated.baseUrl, 'http://localhost:9000/prefix/v1');
        expect(updated.isLlamaCpp, true);
        expect(updated.apiKey, config.apiKey);
      },
    );

    formTest('$platform LAYSO AI links to signup and restores its API URL', (
      tester,
    ) async {
      String? launchedUrl;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          launchedUrl = (call.arguments as Map)['url'] as String?;
          return true;
        },
      );
      await mount(tester, desktop, key: 'LAYSO AI');
      expect(find.textContaining('1🍪', findRichText: true), findsOneWidget);
      final link = desktop
          ? find.textContaining('https://layso.ai', findRichText: true)
          : find.text('layso.ai');
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(launchedUrl, 'https://layso.ai');
      expect(value(tester), 'https://saved.example.com');

      await edit(tester, '');
      await blur(tester);
      await tester.tap(find.byTooltip('Restore default'));
      await tester.pumpAndSettle();
      expect(value(tester), 'https://api.layso.ai/v1');
    });

    formTest(
      '$platform stale undo cannot change a newer draft after changing tabs',
      (tester) async {
        await mount(tester, desktop, adding: true);
        await edit(tester, 'https://first.example.com');
        await blur(tester);
        final oldUndo =
            AppSnackBarManager().activeToasts.first.notification.onAction!;
        await edit(tester, 'https://second.example.com');
        await blur(tester);
        await tester.tap(find.text('Claude').first);
        await tester.pumpAndSettle();
        oldUndo();
        await tester.pumpAndSettle();
        await tester.tap(find.text('OpenAI').first);
        await tester.pumpAndSettle();
        expect(value(tester), 'https://second.example.com/v1');
      },
    );
    formTest(
      '$platform old tab undo cannot change a different created provider',
      (tester) async {
        final settings = await mount(tester, desktop, adding: true);
        await edit(tester, 'https://shared.example.com');
        await blur(tester);
        final oldUndo =
            AppSnackBarManager().activeToasts.first.notification.onAction!;
        await tester.tap(find.text('Claude').first);
        await tester.pumpAndSettle();
        await edit(tester, 'https://shared.example.com');
        await blur(tester);
        final add = find.text('Add', skipOffstage: true).last;
        await tester.ensureVisible(add);
        await tester.tap(add);
        await tester.pumpAndSettle();
        final id = settings.providersOrder.first;
        oldUndo();
        await tester.pumpAndSettle();
        expect(
          settings.getProviderConfig(id).providerType,
          ProviderKind.claude,
        );
        expect(
          settings.getProviderConfig(id).baseUrl,
          'https://shared.example.com/v1',
        );
        expect(settings.getProviderConfig(id).autoVersionDisabled, isFalse);
      },
    );

    formTest(
      '$platform empty and invalid stay visible without changing saved URL',
      (tester) async {
        final settings = await mount(tester, desktop);
        expect(
          settings.getProviderConfig('Relay').baseUrl,
          'https://saved.example.com',
        );
        await edit(tester, '');
        await blur(tester);
        expect(find.text('Required to send requests'), findsOneWidget);
        expect(
          tester.widget<TextField>(baseField).decoration!.hintText,
          startsWith('e.g. '),
        );
        expect(
          settings.getProviderConfig('Relay').baseUrl,
          'https://saved.example.com',
        );
        await settings.setProviderConfig(
          'Relay',
          settings.getProviderConfig('Relay').copyWith(apiKey: 'new-key'),
        );
        await tester.pumpAndSettle();
        expect(value(tester), '');
        await edit(tester, 'htps://bad.example.com');
        await blur(tester);
        expect(
          find.text('Invalid URL; must start with http:// or https://'),
          findsOneWidget,
        );
        expect(
          settings.getProviderConfig('Relay').baseUrl,
          'https://saved.example.com',
        );
        expect(tester.takeException(), isNull);
      },
    );
    formTest('$platform preview, normalization, undo and endpoint splitting', (
      tester,
    ) async {
      final settings = await mount(tester, desktop);
      await edit(tester, 'https://api.example.com');
      expect(
        find.textContaining(
          'https://api.example.com/v1/chat/completions',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'No version in URL; /v1 will be added when you leave the field',
        ),
        findsOneWidget,
      );
      await blur(tester);
      expect(value(tester), 'https://api.example.com/v1');
      expect(settings.getProviderConfig('Relay').baseUrl, value(tester));
      final toast = AppSnackBarManager().activeToasts.first;
      expect(toast.notification.actionLabel, 'Undo');
      toast.notification.onAction!();
      await tester.pumpAndSettle();
      expect(value(tester), 'https://api.example.com');
      expect(settings.getProviderConfig('Relay').autoVersionDisabled, isTrue);
      await edit(tester, 'https://x.com/v2/chat/completions');
      await blur(tester);
      expect(value(tester), 'https://x.com/v2');
      expect(settings.getProviderConfig('Relay').chatPath, '/chat/completions');
      expect(
        find.text(
          'Full endpoint detected; /chat/completions moved to API Path',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
    formTest(
      '$platform deleting the added version disables future completion',
      (tester) async {
        final settings = await mount(tester, desktop);
        await edit(tester, 'https://api.example.com');
        await blur(tester);
        await edit(tester, 'https://api.example.com');
        await blur(tester);
        expect(value(tester), 'https://api.example.com');
        expect(settings.getProviderConfig('Relay').autoVersionDisabled, isTrue);
      },
    );
    formTest('$platform built-in empty URL can be restored', (tester) async {
      final settings = await mount(tester, desktop, key: 'OpenAI');
      await edit(tester, '');
      await blur(tester);
      expect(find.byTooltip('Restore default'), findsOneWidget);
      await tester.tap(find.byTooltip('Restore default'));
      await tester.pumpAndSettle();
      expect(value(tester), 'https://api.openai.com/v1');
      expect(settings.getProviderConfig('OpenAI').baseUrl, value(tester));
      expect(find.text('Required to send requests'), findsNothing);
    });
    formTest(
      '$platform clear appears only while focused and API key uses eye',
      (tester) async {
        await mount(tester, desktop);
        expect(find.byTooltip('Clear'), findsNothing);
        await edit(tester, 'https://api.example.com/v3');
        expect(find.byTooltip('Clear'), findsOneWidget);
        await tester.tap(find.byTooltip('Clear'));
        await tester.pumpAndSettle();
        expect(value(tester), '');
        expect(find.byTooltip('Clear'), findsNothing);
        final keyRow = find.byWidgetPredicate(
          (w) => w is ProviderInputRow && w.trailing == TrailingKind.eye,
        );
        final keyField = find.descendant(
          of: keyRow,
          matching: find.byType(TextField),
        );
        await expectInputConfiguration(
          tester,
          keyField,
          enableSuggestions: false,
          obscureText: true,
        );
        await Scrollable.ensureVisible(tester.element(keyRow), alignment: .45);
        await tester.tap(
          find.descendant(of: keyRow, matching: find.byType(IconButton)),
        );
        await tester.pumpAndSettle();
        await expectInputConfiguration(
          tester,
          keyField,
          enableSuggestions: false,
        );
        final key = tester.widget<TextField>(keyField);
        expect(key.obscureText, isFalse);
        expect(key.style!.fontFamily, 'monospace');
        if (!desktop) {
          await Scrollable.ensureVisible(
            tester.element(find.text('Relay')),
            alignment: .45,
          );
          await tester.tap(find.text('Relay'));
          await tester.pumpAndSettle();
          await expectInputConfiguration(
            tester,
            find.byKey(const ValueKey('provider-name')),
            enableSuggestions: true,
          );
        }
      },
    );
    formTest('$platform add form rejects empty URL and saves normalized URL', (
      tester,
    ) async {
      final settings = await mount(tester, desktop, adding: true);
      final before = settings.providerConfigs.length;
      await edit(tester, '');
      await blur(tester);
      final add = find.text('Add', skipOffstage: true).last;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(settings.providerConfigs.length, before);
      expect(find.text('Required to send requests'), findsOneWidget);
      await edit(tester, 'https://relay.example.com/v3/chat/completions');
      await blur(tester);
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      final created = settings.getProviderConfig(settings.providersOrder.first);
      expect(created.baseUrl, 'https://relay.example.com/v3');
      expect(created.chatPath, '/chat/completions');
    });

    formTest('$platform add completion can be undone after the dialog closes', (
      tester,
    ) async {
      final settings = await mount(tester, desktop, adding: true);
      await edit(tester, 'https://new.example.com');
      final add = find.text('Add', skipOffstage: true).last;
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      final id = settings.providersOrder.first;
      expect(
        settings.getProviderConfig(id).baseUrl,
        'https://new.example.com/v1',
      );
      AppSnackBarManager().activeToasts.first.notification.onAction!();
      await tester.pumpAndSettle();
      expect(settings.getProviderConfig(id).baseUrl, 'https://new.example.com');
      expect(settings.getProviderConfig(id).autoVersionDisabled, isTrue);
    });
    for (final kind in [ProviderKind.claude, ProviderKind.google]) {
      formTest(
        '$platform ${kind.name} hides API path and previews its endpoint',
        (tester) async {
          await mount(tester, desktop, kind: kind);
          await tester.ensureVisible(baseField);
          expect(
            find.byWidgetPredicate(
              (w) => w is ProviderInputRow && w.label == 'API Path',
            ),
            findsNothing,
          );
          final suffix = kind == ProviderKind.claude
              ? '/messages'
              : '/models/{模型}:streamGenerateContent';
          expect(
            find.textContaining(
              'https://saved.example.com$suffix',
              findRichText: true,
            ),
            findsOneWidget,
          );
        },
      );
    }
    formTest('$platform Responses hides API path and previews responses', (
      tester,
    ) async {
      await mount(tester, desktop, responses: true);
      await tester.ensureVisible(baseField);
      expect(
        find.byWidgetPredicate(
          (w) => w is ProviderInputRow && w.label == 'API Path',
        ),
        findsNothing,
      );
      expect(
        find.textContaining(
          'https://saved.example.com/responses',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });
  }
}
