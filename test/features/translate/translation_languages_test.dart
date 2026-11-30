import 'dart:async';

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/core/models/translation_language.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/desktop/desktop_translate_page.dart';
import 'package:Kelivo/features/settings/widgets/custom_theme_widgets.dart';
import 'package:Kelivo/features/translate/pages/translate_page.dart';
import 'package:Kelivo/features/translate/pages/translation_languages_page.dart';
import 'package:Kelivo/features/translate/widgets/translation_languages_editor.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/shared/widgets/ios_switch.dart';
import 'package:Kelivo/shared/widgets/ios_text_button.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/business_test_harness.dart';

Iterable<String> _visibleCodes(SettingsProvider settings) =>
    settings.visibleTranslationLanguages.map((language) => language.code);

class _GatedSettingsProvider extends SettingsProvider {
  _GatedSettingsProvider(super.preferences);

  Completer<void>? languageSaveGate;

  @override
  Future<void> setTranslationLanguages({
    required Iterable<String> visibleCodes,
    required Iterable<LanguageOption> customLanguages,
  }) async {
    await languageSaveGate?.future;
    await super.setTranslationLanguages(
      visibleCodes: visibleCodes,
      customLanguages: customLanguages,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('visible translation languages persist in picker order', () async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    await settings.loaded;
    expect(settings.visibleTranslationLanguages, supportedLanguages);

    await harness.preferences.setStringList(
      'translate_visible_language_codes_v1',
      ['ar', 'bn', 'ar', 'en', 'unsupported'],
    );
    final reloaded = SettingsProvider(BusinessPreferences(harness.repository));
    addTearDown(reloaded.dispose);
    await reloaded.loaded;
    expect(_visibleCodes(reloaded), ['ar', 'bn', 'en']);
  });

  test(
    'custom translation languages retain their names, flags and visibility after reload',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      final portuguese = LanguageOption.custom(
        '  Português (Brasil) ',
        flag: ' 🇧🇷 ',
      );
      const scotland =
          '\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}';
      await settings.setTranslationLanguages(
        visibleCodes: ['ar', portuguese.code, 'en'],
        customLanguages: [
          portuguese,
          LanguageOption.custom('粤语'),
          LanguageOption.custom('Scots', flag: scotland),
          LanguageOption.custom('PORTUGUÊS (BRASIL)', flag: '🇵🇹'),
          LanguageOption.custom('English', flag: '🇬🇧'),
          LanguageOption.custom(' ', flag: '🇺🇸'),
        ],
      );
      await settings.setTranslationLanguages(
        visibleCodes: [],
        customLanguages: [],
      );

      final reloaded = SettingsProvider(
        BusinessPreferences(harness.repository),
      );
      addTearDown(reloaded.dispose);
      await reloaded.loaded;
      expect(_visibleCodes(reloaded), ['ar', portuguese.code, 'en']);
      expect(
        reloaded.customTranslationLanguages.map(
          (language) => (language.displayName, language.flag),
        ),
        [('Português (Brasil)', '🇧🇷'), ('粤语', '🌐'), ('Scots', scotland)],
      );
      expect(reloaded.visibleTranslationLanguages[1].flag, '🇧🇷');
    },
  );

  test(
    'editing and deleting a saved custom target preserve selection integrity',
    () async {
      final harness = await createBusinessTestHarness();
      const code = 'custom:Portuguese';
      await harness.preferences.setMany({
        'translate_custom_languages_v1': '{"Portuguese":"🇵🇹"}',
        'translate_visible_language_codes_v1': ['ar', code, 'en'],
        'translate_target_lang_v1': code,
      });

      Future<SettingsProvider> reload() async {
        final settings = SettingsProvider(
          BusinessPreferences(harness.repository),
        );
        addTearDown(settings.dispose);
        await settings.loaded;
        return settings;
      }

      final settings = await reload();
      expect(settings.customTranslationLanguages.single.code, code);
      expect(_visibleCodes(settings), ['ar', code, 'en']);

      await settings.setTranslationLanguages(
        visibleCodes: _visibleCodes(settings),
        customLanguages: [
          LanguageOption.custom(
            'Brazilian Portuguese',
            code: code,
            flag: '🇧🇷',
          ),
        ],
      );
      final edited = await reload();
      expect(edited.translateTargetLang, code);
      expect(_visibleCodes(edited), ['ar', code, 'en']);
      expect(
        edited.visibleTranslationLanguages[1].displayName,
        'Brazilian Portuguese',
      );
      expect(edited.visibleTranslationLanguages[1].flag, '🇧🇷');

      await edited.setTranslationLanguages(
        visibleCodes: ['ar', 'en'],
        customLanguages: [],
      );
      await edited.setTranslateTargetLang(code);
      final deleted = await reload();
      expect(deleted.customTranslationLanguages, isEmpty);
      expect(_visibleCodes(deleted), ['ar', 'en']);
      expect(deleted.translateTargetLang, isNull);
    },
  );

  test(
    'queued selections stay immediate and skip a concurrently deleted target',
    () async {
      final harness = await createBusinessTestHarness();
      final settings = SettingsProvider(harness.preferences);
      addTearDown(settings.dispose);
      final custom = LanguageOption.custom('Portuguese');
      await settings.setTranslationLanguages(
        visibleCodes: ['en', 'bn', custom.code],
        customLanguages: [custom],
      );
      await settings.setTranslateTargetLang('en');

      final release = Completer<void>();
      final pending = harness.preferences.runExclusiveMutation(
        () => release.future,
      );
      final deletion = settings.setTranslationLanguages(
        visibleCodes: ['en', 'bn'],
        customLanguages: [],
      );
      await Future<void>.value();
      final selection = settings.setTranslateTargetLang('bn');
      final targetWhileQueued = settings.translateTargetLang;
      final staleSelection = settings.setTranslateTargetLang(custom.code);
      release.complete();
      await Future.wait([pending, deletion, selection, staleSelection]);

      expect(targetWhileQueued, 'bn');
      expect(settings.translateTargetLang, 'bn');
      expect(harness.preferences.getString('translate_target_lang_v1'), 'bn');
    },
  );

  test('loading preferences keeps a newer queued target choice', () async {
    final harness = await createBusinessTestHarness();
    final release = Completer<void>();
    final pending = harness.preferences.runExclusiveMutation(
      () => release.future,
    );
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    final selected = settings.setTranslateTargetLang('bn');
    await settings.loaded;
    final targetAfterLoad = settings.translateTargetLang;
    release.complete();
    await Future.wait([pending, selected]);

    expect(targetAfterLoad, 'bn');
    expect(harness.preferences.getString('translate_target_lang_v1'), 'bn');
  });

  testWidgets('a localized duplicate does not block editing an existing flag', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness();
    final settings = SettingsProvider(harness.preferences);
    addTearDown(settings.dispose);
    final custom = LanguageOption.custom('俄语');
    await settings.setTranslationLanguages(
      visibleCodes: ['en', custom.code],
      customLanguages: [custom],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: const MaterialApp(
          locale: Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: TranslationLanguagesPage(),
        ),
      ),
    );
    final page = tester.element(find.byType(TranslationLanguagesPage));
    final l10n = AppLocalizations.of(page)!;
    final save = MaterialLocalizations.of(page).saveButtonLabel;
    await tester.tap(find.byTooltip(l10n.translationLanguageManagerEdit));
    await tester.pumpAndSettle();
    expect(find.text(l10n.translationLanguageManagerDuplicate), findsNothing);

    final flagField = find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == '🇺🇸',
    );
    await tester.enterText(flagField, '🇷🇺');
    await tester.pumpAndSettle();
    await tester.tap(find.text(save).hitTestable());
    await tester.pumpAndSettle();
    expect(flagField, findsNothing);
    await tester.tap(find.widgetWithText(IosTextButton, save));
    await tester.pumpAndSettle();
    expect(settings.customTranslationLanguages.single.flag, '🇷🇺');
  });

  testWidgets(
    'the translation toolbar opens the editor and the selector uses the saved order',
    (tester) async {
      final desktop = defaultTargetPlatform == TargetPlatform.macOS;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 640);
      addTearDown(tester.view.reset);
      final harness = await createBusinessTestHarness();
      final settings = _GatedSettingsProvider(harness.preferences);
      final assistants = AssistantProvider(preferences: harness.preferences);
      addTearDown(settings.dispose);
      addTearDown(assistants.dispose);
      await Future.wait([settings.loaded, assistants.loaded]);
      await settings.setTranslationLanguages(
        visibleCodes: ['fr', 'bn', 'en', 'ar'],
        customLanguages: [],
      );
      await settings.setTranslateTargetLang('fr');

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<SettingsProvider>.value(value: settings),
            ChangeNotifierProvider.value(value: assistants),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: desktop
                ? const Scaffold(body: DesktopTranslatePage())
                : const TranslatePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('French'), findsOneWidget);

      final manage = find.byTooltip('Translation languages');
      final save = find.widgetWithText(IosTextButton, 'Save');
      await tester.tap(manage);
      await tester.pumpAndSettle();
      expect(find.byType(TranslationLanguagesEditor), findsOneWidget);
      expect(
        desktop
            ? find.byType(AppDialogHeader)
            : find.byType(TranslationLanguagesPage),
        findsOneWidget,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(find.byType(TranslationLanguagesEditor), findsNothing);
      expect(_visibleCodes(settings), ['fr', 'bn', 'en', 'ar']);

      await tester.tap(manage);
      await tester.pumpAndSettle();
      expect(find.text('Shown in menus'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      final frenchRow = find.byKey(const ValueKey('fr'));
      final frenchSwitch = find.descendant(
        of: frenchRow,
        matching: find.byType(IosSwitch),
      );
      await tester.tap(frenchSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<IosSwitch>(frenchSwitch).value, isFalse);
      expect(_visibleCodes(settings), ['fr', 'bn', 'en', 'ar']);

      await tester.ensureVisible(frenchSwitch);
      await tester.pumpAndSettle();
      // Both controls can request the same change before the next build.
      await tester.tap(
        find.descendant(of: frenchRow, matching: find.text('French')),
      );
      await tester.tap(frenchSwitch);
      await tester.pumpAndSettle();
      final languageList = find.byType(ReorderableListView);
      expect(tester.widget<ReorderableListView>(languageList).itemCount, 4);
      final scrollable = find.descendant(
        of: languageList,
        matching: find.byType(Scrollable),
      );
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(frenchSwitch);
      await tester.pumpAndSettle();

      final arabicHandle = find.descendant(
        of: find.byKey(const ValueKey('ar')),
        matching: find.byType(ReorderableDragStartListener),
      );
      final firstRowTop = tester
          .getTopLeft(find.byKey(const ValueKey('bn')))
          .dy;
      final handleCenter = tester.getCenter(arabicHandle);
      await tester.timedDrag(
        arabicHandle,
        Offset(0, firstRowTop - handleCenter.dy - 40),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(_visibleCodes(settings), ['ar', 'bn', 'en']);
      expect(find.byType(TranslationLanguagesEditor), findsNothing);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('French'), findsNothing);
      expect(find.text('🇸🇦'), findsOneWidget);
      expect(find.text('🇧🇩'), findsOneWidget);
      final arabic = find.text('Arabic');
      expect(
        tester.getTopLeft(arabic).dy,
        lessThan(tester.getTopLeft(find.text('Bangla')).dy),
      );
      await tester.tap(arabic);
      await tester.pumpAndSettle();
      expect(settings.translateTargetLang, 'ar');
      expect(arabic, findsOneWidget);

      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(IosTextButton, 'Add language'));
      await tester.pumpAndSettle();
      Finder field(String label) => find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is IosFormTextField && widget.label == label,
        ),
        matching: find.byType(TextField),
      );
      final nameField = field('Language name');
      final flagField = field('Flag emoji (optional)');
      expect(tester.widget<TextField>(flagField).decoration!.hintText, '🇺🇸');
      await tester.enterText(nameField, ' french ');
      await tester.pumpAndSettle();
      expect(
        find.text('This language is already in the list.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Add').last);
      await tester.pumpAndSettle();
      expect(nameField, findsOneWidget);
      const customName = 'Português (Brasil)';
      const customFlag = '🇧🇷';
      await tester.enterText(nameField, ' $customName ');
      await tester.enterText(flagField, 'A');
      await tester.pumpAndSettle();
      expect(find.text('Enter a single flag emoji.'), findsOneWidget);
      await tester.enterText(flagField, '$customFlag🇵🇹');
      await tester.pumpAndSettle();
      expect(find.text('Enter a single flag emoji.'), findsOneWidget);
      await tester.enterText(flagField, ' $customFlag ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add').last);
      await tester.pumpAndSettle();
      expect(nameField, findsNothing);
      expect(settings.customTranslationLanguages, isEmpty);
      final editor = find.byType(TranslationLanguagesEditor);
      final navigator = Navigator.of(tester.element(editor));
      final gate = settings.languageSaveGate = Completer<void>();
      await tester.tap(save);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      final stayedOpen = editor.evaluate().isNotEmpty;
      gate.complete();
      await tester.pumpAndSettle();
      expect(stayedOpen, isTrue);
      expect(editor, findsNothing);

      final customLanguage = settings.customTranslationLanguages.single;
      expect(customLanguage.displayName, customName);
      expect(customLanguage.flag, customFlag);
      expect(_visibleCodes(settings), ['ar', 'bn', 'en', customLanguage.code]);
      await tester.tap(arabic);
      await tester.pumpAndSettle();
      expect(find.text(customFlag), findsOneWidget);
      await tester.tap(find.text(customName));
      await tester.pumpAndSettle();
      expect(settings.translateTargetLang, customLanguage.code);
      expect(find.text(customFlag), findsOneWidget);

      final edit = find.byTooltip('Edit language');
      const renamed = 'Português brasileiro';
      const updatedFlag = '🇵🇹';
      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(nameField).controller!.text, customName);
      expect(tester.widget<TextField>(flagField).controller!.text, customFlag);
      await tester.enterText(nameField, renamed);
      await tester.enterText(flagField, updatedFlag);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save').hitTestable());
      await tester.pumpAndSettle();
      expect(
        settings.customTranslationLanguages.single.displayName,
        customName,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(settings.translateTargetLang, customLanguage.code);
      expect(_visibleCodes(settings), ['ar', 'bn', 'en', customLanguage.code]);
      expect(find.text(renamed), findsOneWidget);
      expect(find.text(updatedFlag), findsOneWidget);

      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(ValueKey(customLanguage.code)),
          matching: find.byType(IosSwitch),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(_visibleCodes(settings), ['ar', 'bn', 'en']);
      expect(settings.customTranslationLanguages.single.displayName, renamed);
      expect(settings.customTranslationLanguages.single.flag, updatedFlag);

      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.ensureVisible(edit);
      await tester.pumpAndSettle();
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete language'));
      await tester.pumpAndSettle();
      expect(edit, findsNothing);
      expect(settings.customTranslationLanguages.single.displayName, renamed);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(settings.customTranslationLanguages, isEmpty);
      expect(settings.translateTargetLang, isNull);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text(renamed), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.macOS,
    }),
  );
}
