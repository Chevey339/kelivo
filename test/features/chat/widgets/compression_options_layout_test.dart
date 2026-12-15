import '../../../support/compression_options_pump.dart';
import 'package:Kelivo/core/models/compress_context_options.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/core/database/chat_database_repository.dart';
import 'package:Kelivo/core/models/chat_message.dart';
import 'package:Kelivo/core/providers/assistant_provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/core/services/chat/chat_service.dart';
import 'package:Kelivo/core/services/chat/compression_templates.dart';
import 'package:Kelivo/desktop/widgets/desktop_select_dropdown.dart';
import 'package:Kelivo/features/chat/widgets/compress_context_options_dialog.dart';
import 'package:Kelivo/features/chat/widgets/compression_controls.dart';
import 'package:Kelivo/features/chat/widgets/compression_template_library.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/widgets/form_sheet.dart';
import 'package:Kelivo/shared/widgets/ios_form_text_field.dart';
import 'package:Kelivo/theme/theme_factory.dart';
import '../../../support/business_test_harness.dart';

void main() {
  const sonnetModelId = 'claude-sonnet-4-20250514';
  const haikuModelId = 'claude-haiku-4-5';
  for (final mobile in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets('compression layout mobile=$mobile dark=$dark', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = mobile
            ? TargetPlatform.android
            : TargetPlatform.macOS;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = mobile
            ? const Size(360, 800)
            : const Size(1200, 800);
        late SettingsProvider settings;
        late AssistantProvider assistants;
        late ChatService chat;
        final capture = Platform.environment['KELIVO_COMPRESSION_PREVIEW_DIR'];
        await tester.runAsync(() async {
          final harness = await createBusinessTestHarness();
          settings = SettingsProvider(harness.preferences);
          await settings.loaded;
          assistants = AssistantProvider(preferences: harness.preferences);
          await assistants.loaded;
          chat = ChatService(
            existingRepository: ChatDatabaseRepository(harness.database),
          );
          await settings.setProviderConfig(
            'preview',
            ProviderConfig(
              id: 'preview',
              name: 'Anthropic',
              enabled: true,
              apiKey: '',
              baseUrl: 'https://example.test',
              models: const [sonnetModelId, haikuModelId],
              modelOverrides: const {
                sonnetModelId: {'name': 'Claude Sonnet 4'},
                haikuModelId: {'name': 'Claude Haiku 4.5'},
              },
            ),
          );
          await settings.setCurrentModel('preview', sonnetModelId);
          if (capture != null) {
            final loader = FontLoader('CompressionPreview')
              ..addFont(
                File(
                  '/System/Library/Fonts/STHeiti Light.ttc',
                ).readAsBytes().then((b) => ByteData.sublistView(b)),
              );
            await loader.load();
            final icons = FontLoader('packages/lucide_icons_flutter/Lucide')
              ..addFont(
                rootBundle.load(
                  'packages/lucide_icons_flutter/assets/lucide.ttf',
                ),
              );
            await icons.load();
          }
        });
        addTearDown(() {
          settings.dispose();
          assistants.dispose();
          chat.dispose();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          debugDefaultTargetPlatformOverride = null;
        });
        final key = GlobalKey();
        final theme = dark ? buildDarkTheme(null) : buildLightTheme(null);
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: settings),
              ChangeNotifierProvider.value(value: assistants),
              ChangeNotifierProvider.value(value: chat),
            ],
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: Locale(capture == null ? 'en' : 'zh'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: capture == null
                    ? theme
                    : theme.copyWith(
                        textTheme: theme.textTheme.apply(
                          fontFamily: 'CompressionPreview',
                        ),
                      ),
                home: Scaffold(
                  body: Builder(
                    builder: (context) => Center(
                      child: TextButton(
                        child: const Text('Open compression'),
                        onPressed: () => showCompressContextOptions(
                          context: context,
                          builder: (sheet) => CompressContextOptionsDialog(
                            sheet: sheet,
                            previewRequest: (options, config) async =>
                                (prompt: 'Preview', estimatedRequests: 1),
                            loadHistory: () async =>
                                CompressionHistory.fromMessages([
                                  for (var i = 0; i < 10; i++)
                                    ChatMessage(
                                      id: 'u$i',
                                      role: 'user',
                                      content: 'Example $i',
                                      conversationId: 'c',
                                    ),
                                ], const []),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open compression'));
        await settleCompressionOptions(tester);
        final l10n = AppLocalizations.of(
          tester.element(find.byType(CompressContextOptionsDialog)),
        )!;
        Future<void> waitFor(Finder finder) async {
          for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          await settleCompressionOptions(tester);
          expect(finder, findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        Finder field(String label) => find.descendant(
          of: find.widgetWithText(IosFormTextField, label),
          matching: find.byType(TextField),
        );
        final library = find.byType(CompressionTemplateLibrary);
        final createdTemplate = find.byWidgetPredicate(
          (widget) => widget is Text && widget.data == 'Project notes',
        );

        Future<void> saveForm() async {
          await tester.tap(
            find.descendant(
              of: find.byType(FormSheetActions).last,
              matching: find.text(l10n.multiKeyPageSave),
            ),
          );
          await tester.pump();
        }

        expect(
          find.byType(BottomSheet),
          mobile ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
        Future<void> screenshot(String stage) async {
          if (capture == null) return;
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            image.dispose();
            await Directory(capture).create(recursive: true);
            await File(
              '$capture/${mobile ? 'mobile' : 'desktop'}-${dark ? 'dark' : 'light'}-$stage.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
          });
        }

        await screenshot('manual');
        expect(
          find.widgetWithText(TextField, l10n.compressionFocus),
          findsOneWidget,
        );
        expect(find.text(l10n.compressionTemplate), findsOneWidget);
        expect(find.text(l10n.compressionFollowChat), findsOneWidget);
        expect(find.text(l10n.compressionCarryTitle), findsNothing);
        FocusManager.instance.primaryFocus?.unfocus();
        await settleCompressionOptions(tester);
        final modelRow = find.text(l10n.compressContextModelLabel);
        await tester.ensureVisible(modelRow);
        await settleCompressionOptions(tester);
        await tester.tap(modelRow);
        final modelName = find.text('Claude Haiku 4.5');
        await waitFor(modelName);
        await tester.tap(modelName);
        await settleCompressionOptions(tester);
        expect(modelName, findsOneWidget);
        final name = tester.renderObject<RenderParagraph>(modelName);
        expect(name.didExceedMaxLines, isFalse);
        if (!mobile) {
          expect(tester.getCenter(modelName).dy, tester.getCenter(modelRow).dy);
          expect(
            name.size.width,
            greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)),
          );
        }
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(l10n.compressionTemplate));
        await tester.tap(find.text(l10n.compressionTemplate));
        await waitFor(
          find.descendant(
            of: library,
            matching: find.text(l10n.compressionGeneralDescription),
          ),
        );
        expect(find.byType(CompressionTemplateLibrary), findsOneWidget);
        await screenshot('library');
        final lastTemplate = find.descendant(
          of: library,
          matching: find.text(l10n.compressionRoleplay),
        );
        await tester.ensureVisible(lastTemplate);
        await settleCompressionOptions(tester);
        expect(lastTemplate.hitTestable(), findsOneWidget);
        await tester.ensureVisible(
          find.descendant(
            of: library,
            matching: find.text(l10n.compressionGeneral),
          ),
        );
        await settleCompressionOptions(tester);
        Future<void> openBuiltInEditor() async {
          await tester.tap(
            find
                .descendant(
                  of: library,
                  matching: find.byTooltip(l10n.compressionMore),
                )
                .first,
          );
          await settleCompressionOptions(tester);
          await tester.tap(find.text(l10n.compressionEditTemplate));
          await settleCompressionOptions(tester);
        }

        await openBuiltInEditor();
        expect(
          tester
              .widget<TextField>(field(l10n.compressionTemplateName))
              .readOnly,
          isFalse,
        );
        expect(
          tester.widget<TextField>(field(l10n.compressionPrompt)).readOnly,
          isFalse,
        );
        const editedPrompt = 'Keep project constraints and verified results.';
        await tester.enterText(field(l10n.compressionPrompt), editedPrompt);
        final language = find.byWidgetPredicate(
          (widget) =>
              widget is DesktopSelectDropdown<String> &&
              widget.semanticLabel == l10n.compressionLanguage,
        );
        await tester.ensureVisible(language);
        await tester.tap(language);
        await settleCompressionOptions(tester);
        await tester.ensureVisible(find.text('English').last);
        await tester.tap(find.text('English').last);
        await settleCompressionOptions(tester);
        await saveForm();
        await waitFor(
          find.descendant(of: library, matching: find.text(editedPrompt)),
        );
        final savedBuiltIn = await tester.runAsync(
          () => chat.chatRepositoryOrNull!.compression.template('general'),
        );
        expect(savedBuiltIn!.prompt, editedPrompt);
        expect(savedBuiltIn.outputLanguage, 'en');
        expect(savedBuiltIn.builtIn, isTrue);
        await openBuiltInEditor();
        expect(
          tester
              .widget<TextField>(field(l10n.compressionPrompt))
              .controller!
              .text,
          editedPrompt,
        );
        await tester.tap(find.text(l10n.compressionRestoreDefault));
        await settleCompressionOptions(tester);
        expect(
          tester
              .widget<TextField>(field(l10n.compressionPrompt))
              .controller!
              .text,
          builtInCompressionTemplatesForLocale(l10n.localeName).first.prompt,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(FormSheetActions).last,
            matching: find.text(l10n.homePageCancel),
          ),
        );
        await settleCompressionOptions(tester);
        expect(
          (await tester.runAsync(
            () => chat.chatRepositoryOrNull!.compression.template(
              'general',
              locale: l10n.localeName,
            ),
          ))!.prompt,
          editedPrompt,
        );
        await openBuiltInEditor();
        await tester.tap(find.text(l10n.compressionRestoreDefault));
        await saveForm();
        await waitFor(
          find.descendant(
            of: library,
            matching: find.text(l10n.compressionGeneralDescription),
          ),
        );
        expect(
          (await tester.runAsync(
            () => chat.chatRepositoryOrNull!.compression.template(
              'general',
              locale: l10n.localeName,
            ),
          ))!.toJson(),
          builtInCompressionTemplatesForLocale(l10n.localeName).first.toJson(),
        );
        // Changing the inherited global template inside the library updates
        // the outer form even without selecting a template for this chat.
        await tester.enterText(
          find.descendant(of: library, matching: find.byType(TextField)),
          l10n.compressionCode,
        );
        await settleCompressionOptions(tester);
        await tester.tap(
          find.descendant(
            of: library,
            matching: find.byTooltip(l10n.compressionMore),
          ),
        );
        await settleCompressionOptions(tester);
        await tester.tap(find.text(l10n.compressionSetGlobal));
        await settleCompressionOptions(tester);
        for (
          var i = 0;
          i < 100 && settings.compressionDefaults.templateId != 'code';
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(settings.compressionDefaults.templateId, 'code');
        await tester.tap(
          find.descendant(
            of: library,
            matching: find.byTooltip(l10n.commonClose),
          ),
        );
        await settleCompressionOptions(tester);
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is CompressionSettingRow &&
                w.label == l10n.compressionTemplate &&
                w.value == l10n.compressionCode,
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(l10n.compressionTemplate));
        await waitFor(library);
        await tester.tap(find.byTooltip(l10n.compressionNewTemplate));
        await settleCompressionOptions(tester);
        await tester.enterText(
          field(l10n.compressionTemplateName),
          'Project notes',
        );
        await tester.enterText(
          field(l10n.compressionPrompt),
          'Summarize decisions and next steps:\n{content}',
        );
        await settleCompressionOptions(tester);
        await screenshot('editor');
        if (mobile) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await settleCompressionOptions(tester);
          expect(tester.takeException(), isNull);
          expect(
            find.text(l10n.multiKeyPageSave).hitTestable(),
            findsOneWidget,
          );
          tester.view.resetViewInsets();
          await settleCompressionOptions(tester);
        }
        await saveForm();
        await waitFor(find.byType(CompressionTemplateLibrary));
        await tester.enterText(
          find.descendant(of: library, matching: find.byType(TextField)),
          'Project notes',
        );
        await waitFor(createdTemplate);
        await tester.tap(createdTemplate);
        await settleCompressionOptions(tester);
        expect(find.byType(CompressionTemplateLibrary), findsNothing);
        expect(find.text('Project notes'), findsOneWidget);
        if (dark) {
          await toggleCompressionSources(tester);
          await toggleCompressionSources(tester);
        }
        await tester.ensureVisible(find.text(l10n.compressionTemplate));
        await tester.tap(find.text(l10n.compressionTemplate));
        await waitFor(library);
        await tester.enterText(
          find.descendant(of: library, matching: find.byType(TextField)),
          'Project notes',
        );
        final libraryTemplate = find.descendant(
          of: library,
          matching: createdTemplate,
        );
        await waitFor(libraryTemplate);
        await tester.tap(
          find.descendant(
            of: library,
            matching: find.byTooltip(l10n.compressionMore),
          ),
        );
        await settleCompressionOptions(tester);
        await tester.tap(find.text(l10n.homePageDelete));
        await settleCompressionOptions(tester);
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is DesktopSelectDropdown<String> &&
                w.semanticLabel == l10n.compressionReplacementTemplate,
          ),
        );
        await settleCompressionOptions(tester);
        await tester.tap(find.text(l10n.compressionCode).last);
        await settleCompressionOptions(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(FormSheetActions).last,
            matching: find.text(l10n.homePageDelete),
          ),
        );
        await settleCompressionOptions(tester);
        for (var i = 0; i < 100 && libraryTemplate.evaluate().isNotEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(libraryTemplate, findsNothing);
        await tester.tap(
          find.descendant(
            of: library,
            matching: find.byTooltip(l10n.commonClose),
          ),
        );
        final selectedReplacement = find.byWidgetPredicate(
          (w) =>
              w is CompressionSettingRow &&
              w.label == l10n.compressionTemplate &&
              (w.value == l10n.compressionGeneral ||
                  w.value == l10n.compressionCode),
        );
        await waitFor(selectedReplacement);
        expect(
          tester.widget<CompressionSettingRow>(selectedReplacement).value,
          l10n.compressionCode,
        );
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        await tester.ensureVisible(field(l10n.compressionKeepTurns));
        await tester.tap(find.text(l10n.compressionKeepTurns));
        await settleCompressionOptions(tester);
        final keepField = tester.widget<TextField>(
          field(l10n.compressionKeepTurns),
        );
        expect(keepField.focusNode!.hasFocus, isTrue);
        expect(
          keepField.controller!.selection,
          TextSelection(
            baseOffset: 0,
            extentOffset: keepField.controller!.text.length,
          ),
        );
        await toggleCompressionSources(tester);
        expect(field(l10n.compressionKeepTurns), findsOneWidget);
        expect(
          find.widgetWithText(TextField, l10n.compressionFocus),
          findsOneWidget,
        );
        await screenshot('settings');
        await toggleCompressionSources(tester);
        expect(settings.compressionDefaults.modelId, isNull);
        expect(settings.compressionDefaults.triggerInputRatio, .8);
        final selected = await tester.runAsync(
          () => chat.chatRepositoryOrNull!.compression.templates(),
        );
        expect(settings.compressionDefaults.templateId, 'code');
        expect(selected!.where((t) => t.name == 'Project notes'), isEmpty);
        // Resetting the override immediately restores the current chat model.
        FocusManager.instance.primaryFocus?.unfocus();
        await settleCompressionOptions(tester);
        await tester.ensureVisible(modelRow);
        await settleCompressionOptions(tester);
        await tester.tap(modelRow);
        await settleCompressionOptions(tester);
        expect(find.text(l10n.compressionChatModel), findsOneWidget);
        await tester.ensureVisible(find.text(l10n.compressionChatModel).first);
        await settleCompressionOptions(tester);
        await tester.tap(find.text(l10n.compressionChatModel).first);
        await settleCompressionOptions(tester);
        expect(find.text(l10n.compressionFollowChat), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
