import "../../../support/business_test_harness.dart";
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/features/provider/pages/provider_detail_page.dart';
import 'package:Kelivo/features/model/pages/model_spec_edit_page.dart';
import 'package:Kelivo/features/provider/widgets/provider_avatar.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart' show LucideIcons;
import 'package:Kelivo/shared/widgets/ios_checkbox.dart';
import 'package:Kelivo/shared/widgets/model_tag_wrap.dart';

Future<SettingsProvider> _createSettings(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsProvider(createBusinessTestPreferences());
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
  await settings.setProviderConfig(
    'TestProvider',
    ProviderConfig(
      id: 'TestProvider',
      enabled: true,
      name: 'Test Provider',
      apiKey: 'test-key',
      baseUrl: 'https://example.test',
      providerType: ProviderKind.openai,
      models: const ['model-a', 'model-b'],
    ),
  );
  return settings;
}

Widget _buildHarness({
  required SettingsProvider settings,
  required Widget child,
  Locale? locale,
  ThemeData? theme,
  TextScaler? textScaler,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<SettingsProvider>.value(value: settings),
      ChangeNotifierProvider<ChatService>(create: (_) => ChatService()),
      ChangeNotifierProvider<AssistantProvider>(
        create: (_) =>
            AssistantProvider(preferences: createBusinessTestPreferences()),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      theme: theme,
      builder: (context, child) {
        final scaler = textScaler;
        if (scaler == null || child == null) return child ?? const SizedBox();
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child,
        );
      },
      home: child,
    ),
  );
}

Future<void> _pumpSelectedToolbar(
  WidgetTester tester, {
  required double width,
  TextScaler? textScaler,
}) async {
  tester.view.physicalSize = Size(width, 720);
  tester.view.devicePixelRatio = 1;

  final settings = await _createSettings(tester);
  await tester.pumpWidget(
    _buildHarness(
      settings: settings,
      locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
      textScaler: textScaler,
      child: const ProviderDetailPage(
        keyName: 'TestProvider',
        displayName: 'Test Provider',
      ),
    ),
  );
  await tester.pumpAndSettle();

  await tester.tap(find.text('模型'));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Lucide.CheckSquare).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text('全选'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'mobile provider values and model actions inherit the app font',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = await _createSettings(tester);
      addTearDown(settings.dispose);
      const family = 'ProviderTestFont';
      const fallback = ['ProviderFallback'];
      await tester.pumpWidget(
        _buildHarness(
          settings: settings,
          locale: const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
          ),
          theme: ThemeData(fontFamily: family, fontFamilyFallback: fallback),
          child: const ProviderDetailPage(
            keyName: 'TestProvider',
            displayName: 'Test Provider',
          ),
        ),
      );
      await tester.pumpAndSettle();

      void expectFont(String label) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(paragraph.text.style?.fontFamily, family, reason: label);
        expect(
          paragraph.text.style?.fontFamilyFallback,
          fallback,
          reason: label,
        );
      }

      expectFont('其他');
      await tester.tap(find.text('模型'));
      await tester.pumpAndSettle();
      expectFont('2 个模型');
      expectFont('多选');
      expectFont('获取');
      await tester.tap(find.text('多选'));
      await tester.pumpAndSettle();
      expectFont('0');
      expectFont('检测');
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  for (final (width, scale) in [(390.0, 1.0), (320.0, 1.8)]) {
    testWidgets(
      'mobile model rows keep long names, badges and actions usable at $width / $scale',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final settings = await _createSettings(tester);
        addTearDown(settings.dispose);
        const longName =
            'vendor/this-model-has-a-long-unbroken-identifier-and-an-important-version-suffix-20261204';
        final cfg = settings.getProviderConfig('TestProvider');
        await settings.setProviderConfig(
          cfg.id,
          cfg.copyWith(
            models: ['model-a', longName],
            modelOverrides: {
              'model-a': {'name': 'Seed', 'contextWindow': 1000000},
              longName: {
                'name': '   ',
                'input': ['text', 'image', 'audio', 'video', 'pdf'],
                'abilities': ['tool', 'reasoning'],
                'contextWindow': 128000,
              },
            },
          ),
        );
        await tester.pumpWidget(
          _buildHarness(
            settings: settings,
            locale: const Locale('en'),
            textScaler: TextScaler.linear(scale),
            child: const ProviderDetailPage(
              keyName: 'TestProvider',
              displayName: 'Test Provider',
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Models'));
        await tester.pumpAndSettle();

        Finder row(String id) => find.byKey(ValueKey('model-$id'));
        Finder inside(String id, Finder child) =>
            find.descendant(of: row(id), matching: child);
        Finder edit(String id) => inside(id, find.byIcon(Lucide.ChevronRight));
        final title = inside(
          longName,
          find.byWidgetPredicate(
            (w) => w is Text && w.semanticsLabel == longName,
          ),
        );
        expect(inside('model-a', find.text('Seed')), findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: title, matching: find.byType(RichText)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        final rendered = paragraph.text.toPlainText();
        expect(rendered.replaceAll('\u200b', ''), longName);
        expect(
          paragraph.getBoxesForSelection(
            TextSelection(
              baseOffset: rendered.length - 1,
              extentOffset: rendered.length,
            ),
          ),
          isNotEmpty,
        );
        expect(
          tester.getTopLeft(inside(longName, find.byType(ModelCapsulesRow))).dy,
          greaterThanOrEqualTo(tester.getBottomLeft(title).dy),
        );
        expect(
          tester.getTopLeft(inside('model-a', find.text('1M'))).dy,
          greaterThan(tester.getCenter(row('model-a')).dy),
        );
        expect(
          tester.getCenter(edit('model-a')).dx,
          closeTo(tester.getCenter(edit(longName)).dx, .01),
        );
        expect(tester.getSize(row(longName)).height, greaterThanOrEqualTo(54));
        expect(tester.takeException(), isNull);

        for (final (target, id) in [
          (edit('model-a'), 'model-a'),
          (title, longName),
        ]) {
          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(find.byType(ModelSpecEditPage), findsOneWidget);
          expect(
            tester
                .widget<ModelSpecEditPage>(find.byType(ModelSpecEditPage))
                .modelKey,
            id,
          );
          Navigator.of(tester.element(find.byType(ModelSpecEditPage))).pop();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byIcon(Lucide.CheckSquare).first);
        await tester.pumpAndSettle();
        await tester.tap(title);
        await tester.pumpAndSettle();
        final checkbox = inside(longName, find.byType(IosCheckbox));
        expect(tester.widget<IosCheckbox>(checkbox).value, isTrue);
        await tester.tap(checkbox);
        await tester.pumpAndSettle();
        expect(tester.widget<IosCheckbox>(checkbox).value, isFalse);
        expect(find.byType(ModelSpecEditPage), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

  testWidgets('swiping and reordering a model keep the mobile list open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = await _createSettings(tester);
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _buildHarness(
        settings: settings,
        locale: const Locale('en'),
        child: const ProviderDetailPage(
          keyName: 'TestProvider',
          displayName: 'Test Provider',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Models'));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('model-model-a'));
    final second = find.byKey(const ValueKey('model-model-b'));
    final delete = find.descendant(of: first, matching: find.text('Delete'));
    final center = tester.getCenter(first);
    await tester.timedDragFrom(
      center,
      const Offset(-170, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(delete.hitTestable(), findsOneWidget);
    await tester.timedDragFrom(
      center - const Offset(100, 0),
      const Offset(220, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    expect(delete.hitTestable(), findsNothing);

    final start = tester.getCenter(first);
    final end = Offset(
      start.dx,
      tester.getBottomLeft(second).dy + tester.getSize(second).height,
    );
    final gesture = await tester.startGesture(start);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveTo(end);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(settings.getProviderConfig('TestProvider').models, [
      'model-b',
      'model-a',
    ]);
    expect(find.byType(ModelSpecEditPage), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
    'mobile provider LobeHub dialog restores and switches icon style',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = await _createSettings(tester);
      addTearDown(settings.dispose);
      await tester.pumpWidget(
        _buildHarness(
          settings: settings,
          locale: const Locale('en'),
          child: const ProviderDetailPage(
            keyName: 'TestProvider',
            displayName: 'Test Provider',
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> open() async {
        await tester.tap(find.byType(ProviderAvatar).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enter LobeHub Icon'));
        await tester.pumpAndSettle();
      }

      await open();
      await tester.enterText(
        find.byKey(const ValueKey('provider-lobehub-icon-field')),
        'nvidia',
      );
      await tester.tap(find.text('Monochrome'));
      await tester.tap(
        find.byKey(const ValueKey('provider-lobehub-icon-save')),
      );
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('TestProvider').avatarMonochrome,
        isTrue,
      );
      await open();
      expect(find.text('nvidia'), findsOneWidget);
      await tester.tap(find.text('Color'));
      await tester.tap(
        find.byKey(const ValueKey('provider-lobehub-icon-save')),
      );
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('TestProvider').avatarMonochrome,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('mobile conversation cache key switch saves and restores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final settings = await _createSettings(tester);
    addTearDown(settings.dispose);
    Widget page() => _buildHarness(
      settings: settings,
      locale: const Locale('en'),
      child: const ProviderDetailPage(
        keyName: 'TestProvider',
        displayName: 'Test Provider',
      ),
    );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    final cacheSwitch = find.byWidgetPredicate(
      (widget) =>
          widget is IosSwitch &&
          widget.semanticLabel == 'Send Conversation Cache Key',
    );
    expect(cacheSwitch, findsOneWidget);
    expect(tester.widget<IosSwitch>(cacheSwitch).value, isFalse);
    await tester.ensureVisible(cacheSwitch);
    await tester.tap(cacheSwitch);
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('TestProvider').promptCacheKeyEnabled,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(tester.widget<IosSwitch>(cacheSwitch).value, isTrue);
    await tester.ensureVisible(cacheSwitch);
    await tester.tap(cacheSwitch);
    await tester.pumpAndSettle();
    expect(
      settings.getProviderConfig('TestProvider').promptCacheKeyEnabled,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    await settings.setProviderConfig(
      'TestProvider',
      settings
          .getProviderConfig('TestProvider')
          .copyWith(providerType: ProviderKind.google),
    );
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(cacheSwitch, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selection dock keeps delete before the expanding detect button',
    (tester) async {
      tester.view.physicalSize = const Size(400, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await _pumpSelectedToolbar(tester, width: 400);

      final detectText = find.text('检测');
      expect(find.text('取消全选'), findsOneWidget);
      expect(detectText, findsOneWidget);
      expect(tester.getSize(detectText).width, greaterThan(20));
      expect(
        tester.getCenter(find.text('删除').hitTestable()).dx,
        lessThan(tester.getCenter(detectText).dx),
      );
      expect(find.byIcon(Lucide.HeartPulse), findsOneWidget);
      expect(find.byIcon(Lucide.Trash2), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'bulk protocol action applies and undoes only the selected protocol',
    (tester) async {
      addTearDown(tester.view.reset);
      await _pumpSelectedToolbar(tester, width: 360);
      final settings = tester
          .element(find.byType(ProviderDetailPage))
          .read<SettingsProvider>();
      await tester.tap(find.byIcon(LucideIcons.plug).hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Claude Messages'));
      await tester.pumpAndSettle();
      final cfg = settings.getProviderConfig('TestProvider');
      expect(cfg.hasClaudeModels, isTrue);
      expect(cfg.differentProtocolCount, 2);
      expect(find.text('Claude'), findsNWidgets(2));
      AppSnackBarManager().activeToasts.first.notification.onAction!();
      AppSnackBarManager().dismissAll();
      await tester.pumpAndSettle();
      expect(
        settings.getProviderConfig('TestProvider').differentProtocolCount,
        0,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('model selection toolbar does not overflow on narrow phones', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in const <double>[320, 360, 375, 390, 400]) {
      await _pumpSelectedToolbar(tester, width: width);

      expect(
        find.byIcon(Lucide.HeartPulse).hitTestable(),
        width == 320 ? findsNothing : findsOneWidget,
      );
      expect(find.byIcon(Lucide.Trash2).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'width $width');

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('model selection toolbar shows tooltip on long press', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpSelectedToolbar(tester, width: 320);

    expect(find.text('使用流式'), findsNothing);

    await tester.longPress(find.text('流式'));
    await tester.pumpAndSettle();

    expect(find.text('使用流式'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile provider config groups extra settings under More', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = await _createSettings(tester);
    addTearDown(settings.dispose);
    await tester.pumpWidget(
      _buildHarness(
        settings: settings,
        locale: const Locale('en'),
        child: const ProviderDetailPage(
          keyName: 'TestProvider',
          displayName: 'Test Provider',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l = AppLocalizations.of(
      tester.element(find.byType(ProviderDetailPage)),
    )!;
    final entries = [
      l.requestBudgetTitle,
      l.providerDetailPageNetworkTab,
      l.providerDetailPageCustomRequestTitle,
      l.providerPricingEntry,
    ];
    for (final label in entries) {
      expect(find.text(label), findsNothing);
    }
    Future<void> tapLabel(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(find.text(l.providerDetailPageMore));
    await tapLabel(l.providerDetailPageMore);
    for (final label in entries) {
      expect(find.text(label), findsOneWidget);
    }

    await tapLabel(l.requestBudgetTitle);
    await tester.enterText(find.byKey(const ValueKey('request-budget-2')), '3');
    await tapLabel(l.assistantEditEmojiDialogSave);
    expect(
      settings.getProviderConfig('TestProvider').requestBudget.imageCount,
      3,
    );
    expect(find.text(l.requestBudgetCustom), findsOneWidget);

    await tapLabel(l.providerPricingEntry);
    await tester.enterText(
      find.byKey(const ValueKey('provider-pricing-rate')),
      '2',
    );
    await tapLabel(l.statsPageCustomRangeApply);
    expect(settings.getProviderConfig('TestProvider').priceRate, 2);
    expect(find.text('× 2'), findsOneWidget);

    await tapLabel(l.providerDetailPageCustomRequestTitle);

    final addHeader = find.byKey(const ValueKey('provider-custom-header-add'));
    await tester.ensureVisible(addHeader);
    await tester.pumpAndSettle();
    await tester.tap(addHeader);
    await tester.pump();

    expect(
      settings.getProviderConfig('TestProvider').customHeaders,
      hasLength(1),
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-custom-header-name-0')),
      'X-Mobile',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-custom-header-value-0')),
      'saved',
    );
    await tester.pump();

    expect(settings.getProviderConfig('TestProvider').customHeaders, [
      {'name': 'X-Mobile', 'value': 'saved'},
    ]);
    await tester.tap(find.byIcon(Lucide.ArrowLeft));
    await tester.pumpAndSettle();
    expect(find.text(l.providerPricingEntry), findsOneWidget);
    await tester.tap(find.byIcon(Lucide.ArrowLeft));
    await tester.pumpAndSettle();
    expect(find.text(l.providerDetailPageMore), findsOneWidget);
    expect(find.text(l.providerDetailPageConfigTab), findsOneWidget);
    expect(find.text(l.providerPricingEntry), findsNothing);
  });
}
