import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/models/time_pricing.dart';
import 'package:Kelivo/desktop/model_spec_edit_dialog.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/limits_pricing_section.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/model_spec_form_controller.dart';
import 'package:Kelivo/features/model/widgets/model_spec_form/time_pricing_forms.dart';
import 'package:Kelivo/l10n/app_localizations.dart';

import '../../../../support/business_test_harness.dart';

void main() {
  final config = ProviderConfig(
    id: 'test',
    name: 'Test',
    enabled: true,
    apiKey: '',
    baseUrl: 'https://example.test',
    providerType: ProviderKind.openai,
    models: const ['model'],
    modelOverrides: const {
      'model': {
        'pricing': {
          'input': 1,
          'output': 4,
          'cacheRead': .02,
          'currency': 'CNY',
        },
      },
    },
  );
  test('toggling off a blank schedule does not pin catalog prices', () {
    final form = ModelSpecFormController(
      config: config.copyWith(modelOverrides: const {}),
      modelKey: 'model',
      isNew: false,
    );
    addTearDown(form.dispose);
    form.setSchedule(TimePricing(enabled: true));
    form.setSchedule(TimePricing());
    expect(form.draft.pricing, isNull);
  });

  Finder byKey(String key) => find.byKey(ValueKey(key));
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  void resize(WidgetTester t, Size size) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
  }

  Widget app(Widget home) => MaterialApp(
    locale: const Locale('zh'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: Scaffold(body: home),
  );

  testWidgets(
    'mobile schedule drafts stay local until Done, including preview and exclusions',
    (t) async {
      resize(t, const Size(375, 812));
      final form = ModelSpecFormController(
        config: config,
        modelKey: 'model',
        isNew: false,
      );
      addTearDown(form.dispose);
      await t.pumpWidget(
        app(
          SingleChildScrollView(child: LimitsPricingSection(controller: form)),
        ),
      );
      await tap(t, byKey('model-spec-time-pricing'));
      await tap(t, byKey('time-pricing-switch'));
      await tap(t, byKey('time-pricing-add'));
      expect(find.byType(BottomSheet), findsOneWidget);
      await tap(t, find.text('每天').last);
      final rate = find.descendant(
        of: byKey('period-factor'),
        matching: find.byType(TextField),
      );
      await t.enterText(rate, '-1');
      await t.pumpAndSettle();
      expect(find.text('请输入不小于 0 的倍率。'), findsOneWidget);
      await t.enterText(rate, '0,5');
      await t.pumpAndSettle();
      expect(find.text('请输入不小于 0 的倍率。'), findsNothing);
      await t.enterText(rate, '2');
      await t.pumpAndSettle();
      await tap(t, find.text('完成').last);
      expect(form.schedule, isNull);
      await tap(t, byKey('time-pricing-zone'));
      await t.enterText(find.byType(TextField).last, 'Shanghai');
      await t.pumpAndSettle();
      await tap(t, find.text('Asia/Shanghai'));
      final slider = byKey('time-pricing-slider');
      await t.ensureVisible(slider);
      await t.pumpAndSettle();
      t.widget<Slider>(slider).onChanged!(719);
      await t.pumpAndSettle();
      expect(find.text('¥0.028'), findsOneWidget);
      t.widget<Slider>(slider).onChanged!(720);
      await t.pumpAndSettle();
      expect(find.text('¥0.014'), findsOneWidget);
      await tap(t, byKey('time-pricing-cost'));
      expect(find.text('费用试算'), findsWidgets);
      await tap(t, find.text('取消').last);
      await tap(t, byKey('time-pricing-exclude'));
      await tap(t, find.text('13'));
      await tap(t, find.text('14'));
      await tap(t, find.text('完成').last);
      await tap(t, byKey('time-pricing-done'));
      expect(form.schedule!.zone, 'Asia/Shanghai');
      expect(form.schedule!.excluded, hasLength(2));
      expect(form.schedule!.periods.single.weekdays, hasLength(7));
      await tap(t, byKey('model-spec-time-pricing'));
      await tap(t, byKey('time-pricing-switch'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(form.schedule!.enabled, isTrue);
      await tap(t, byKey('model-spec-time-pricing'));
      await tap(t, byKey('time-pricing-switch'));
      await tap(t, byKey('time-pricing-done'));
      expect(form.schedule!.enabled, isFalse);
      expect(form.schedule!.periods, hasLength(1));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'desktop editor saves and reloads a schedule without opening a bottom sheet',
    (t) async {
      resize(t, const Size(1250, 850));
      final harness = await createBusinessTestHarness(initial: {});
      final settings = SettingsProvider(harness.preferences);
      await settings.loaded;
      await settings.setProviderConfig('test', config);
      await t.pumpWidget(
        ChangeNotifierProvider.value(
          value: settings,
          child: app(
            Builder(
              builder: (context) => TextButton(
                onPressed: () => showDesktopModelSpecEditDialog(
                  context,
                  providerKey: 'test',
                  modelKey: 'model',
                  openPricing: true,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tap(t, find.text('Open'));
      await tap(t, byKey('model-spec-time-pricing'));
      await tap(t, byKey('time-pricing-switch'));
      await tap(t, byKey('time-pricing-add'));
      expect(find.byType(PricePeriodForm), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tap(t, find.text('完成'));
      expect(settings.usagePriceFor('test', 'model')!.schedule, isNull);
      await tap(t, byKey('model-spec-confirm'));
      expect(
        settings
            .usagePriceFor('test', 'model')!
            .schedule!
            .periods
            .single
            .factor,
        2,
      );
      await tap(t, find.text('Open'));
      await tap(t, byKey('model-spec-time-pricing'));
      await tap(t, byKey('time-pricing-period-0'));
      await tap(t, find.text('删除时段'));
      await t.pump(const Duration(seconds: 4));
      await t.pumpAndSettle();
      await tap(t, find.text('取消').last);
      expect(
        settings
            .usagePriceFor('test', 'model')!
            .schedule!
            .periods
            .single
            .factor,
        2,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
