import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markstream/markstream.dart';
import 'package:provider/provider.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/features/chat/widgets/chat_surface.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/shared/markdown/highlight_adapter.dart';
import 'package:Kelivo/shared/markdown/diagram_code_blocks.dart';
import 'package:Kelivo/shared/markdown/kelivo_markdown_extensions.dart';
import 'package:Kelivo/shared/markdown/markdown_surface_scope.dart';
import 'package:Kelivo/shared/markdown/markdown_with_code_highlight.dart';
import 'package:Kelivo/shared/widgets/export_capture_scope.dart';
import 'package:Kelivo/shared/widgets/plantuml_block.dart';
import 'package:Kelivo/theme/app_semantic_colors.dart';
import 'package:Kelivo/theme/chat_bubble_style.dart';
import 'package:Kelivo/theme/palettes.dart';
import 'package:Kelivo/utils/svg_image_provider.dart';

import '../../support/business_test_harness.dart';
import '../../support/markdown_backdrop_host.dart';
import '../../support/markdown_render_helpers.dart';

double _contrast(Color ink, Color background) {
  final a = Color.alphaBlend(ink, background).computeLuminance();
  final b = background.computeLuminance();
  return a >= b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

Iterable<TextSpan> _spans(TextSpan span) sync* {
  yield span;
  for (final child in span.children ?? const <InlineSpan>[]) {
    if (child is TextSpan) yield* _spans(child);
  }
}

Iterable<(String, Color)> _textInks(TextSpan span, [Color? inherited]) sync* {
  final ink = span.style?.color ?? inherited;
  if (span.text?.isNotEmpty ?? false) yield (span.text!, ink!);
  for (final child in span.children ?? const <InlineSpan>[]) {
    if (child is TextSpan) yield* _textInks(child, ink);
  }
}

Future<TextSpan> _highlight(MarkstreamCodeBlock code) async =>
    code.highlighter!.highlight(
      code.node.code,
      language: code.node.info,
      style: code.theme.code.text,
      brightness: code.theme.brightness,
    );

const _source =
    'Body\n\n```dart\n// comment\nfinal count = 1;\n```\n\n'
    '| Header |\n| --- |\n| Cell |';

Future<MarkstreamCodeBlock> _mount(
  WidgetTester tester,
  SettingsProvider settings,
  ColorScheme scheme, {
  String source = _source,
  bool wallpaper = true,
  bool user = false,
  bool exporting = false,
  Color? canvasColor,
}) async {
  Widget child = SingleChildScrollView(
    child: Builder(
      builder: (context) => buildSharedChatSurface(
        context,
        target: user
            ? ChatBubbleStyleTarget.user
            : ChatBubbleStyleTarget.assistant,
        borderRadius: BorderRadius.circular(16),
        padding: const EdgeInsets.all(12),
        defaultColor: user
            ? scheme.primary.withValues(
                alpha: scheme.brightness == Brightness.dark ? .15 : .08,
              )
            : null,
        bare: !user && !settings.assistantBodyBubbleVisible,
        child: MarkdownWithCodeHighlight(text: source),
      ),
    ),
  );
  if (wallpaper) child = MarkdownWallpaperTestHost(child: child);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: settings,
      child: MaterialApp(
        theme: ThemeData(colorScheme: scheme, brightness: scheme.brightness),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          backgroundColor: canvasColor,
          body: ExportCaptureScope(enabled: exporting, child: child),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return tester.widget<MarkstreamCodeBlock>(find.byType(MarkstreamCodeBlock));
}

void main() {
  for (final dark in [false, true]) {
    final scheme = dark
        ? ThemePalettes.defaultPalette.dark
        : ThemePalettes.defaultPalette.light;
    testWidgets(
      'custom bubbles keep code readable in the app brightness, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        for (final style in [
          ChatMessageBackgroundStyle.frosted,
          ChatMessageBackgroundStyle.solid,
        ]) {
          await settings.setChatMessageBackgroundStyle(style);
          for (final legacy in [false, true]) {
            await settings.setUseLegacyCodeBlockStyle(legacy);
            for (final background in [0xff80a6ad, 0xffffffff, 0xff000000]) {
              await settings.setChatBubbleStyleOverrides(
                ChatBubbleStyleOverrides(
                  backgroundArgbLight: background,
                  backgroundArgbDark: background,
                  frostedOpacity: .66,
                  solidOpacity: 1,
                ),
              );
              for (final wallpaper in [false, true]) {
                final code = await _mount(
                  tester,
                  settings,
                  scheme,
                  wallpaper: wallpaper,
                  source:
                      "```dart\n// comment\nfinal count = 1;\nfinal text = 'value';\n```",
                );
                final reason =
                    '$style legacy=$legacy background=$background wallpaper=$wallpaper';
                expect(
                  code.theme.brightness,
                  scheme.brightness,
                  reason: reason,
                );
                final surface = tester.widget<Container>(
                  find.byKey(const ValueKey('markstream-code-surface')),
                );
                final fill = (surface.decoration! as BoxDecoration).color!;
                expect(
                  ThemeData.estimateBrightnessForColor(fill),
                  scheme.brightness,
                  reason: reason,
                );
                final highlighted =
                    renderParagraphs(
                          find.byType(MarkstreamCodeContent),
                        ).single.text
                        as TextSpan;
                final bubble = resolveBubbleStyle(
                  scheme,
                  scheme.brightness,
                  style,
                  settings.chatBubbleStyleOverrides,
                ).background;
                for (final underlay in [Colors.black, Colors.white]) {
                  final visibleFill = Color.alphaBlend(
                    fill,
                    Color.alphaBlend(bubble, underlay),
                  );
                  expect(
                    _contrast(code.theme.code.text.color!, visibleFill),
                    greaterThanOrEqualTo(7),
                    reason: reason,
                  );
                  for (final (text, ink) in _textInks(highlighted)) {
                    if (text.trim().isEmpty) continue;
                    expect(
                      _contrast(ink, visibleFill),
                      greaterThanOrEqualTo(4.5),
                      reason: '$reason text=$text',
                    );
                  }
                }
              }
            }
          }
        }
      },
    );
    testWidgets(
      'SVG source keeps syntax readable on custom bubbles, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        debugMermaidBitmapRenderOverride = (_, __, ___) async =>
            MermaidBitmapRenderResult.unsupported();
        addTearDown(() => debugMermaidBitmapRenderOverride = null);
        await settings.setChatMessageBackgroundStyle(
          ChatMessageBackgroundStyle.solid,
        );
        final background = dark ? Colors.white : Colors.black;
        await settings.setChatBubbleStyleOverrides(
          ChatBubbleStyleOverrides(
            backgroundArgbLight: background.toARGB32(),
            backgroundArgbDark: background.toARGB32(),
            solidOpacity: 1,
          ),
        );
        for (final legacy in [false, true]) {
          await settings.setUseLegacyCodeBlockStyle(legacy);
          for (final wallpaper in [false, true]) {
            await _mount(
              tester,
              settings,
              scheme,
              wallpaper: wallpaper,
              source:
                  '```dart\nfinal value = 1;\n```\n\n```svg\n<svg viewBox="0 0 20 20"><circle r="5" /></svg>\n```',
            );
            await tester.pump(const Duration(milliseconds: 240));
            await tester.pumpAndSettle();
            await tester.ensureVisible(find.text('Code'));
            await tester.tap(find.text('Code'));
            await tester.pumpAndSettle();
            final diagramFinder = find.byType(KelivoDiagramBlock);
            final diagram = tester.widget<KelivoDiagramBlock>(diagramFinder);
            final surface = tester.widget<Container>(
              find
                  .descendant(
                    of: diagramFinder,
                    matching: find.byWidgetPredicate(
                      (widget) =>
                          widget is Container &&
                          widget.decoration is BoxDecoration &&
                          (widget.decoration! as BoxDecoration).color ==
                              diagram.theme.colors.fillBlock,
                    ),
                  )
                  .first,
            );
            final fill = (surface.decoration! as BoxDecoration).color!;
            final content = find.descendant(
              of: diagramFinder,
              matching: find.byType(MarkstreamCodeContent),
            );
            final highlighted =
                renderParagraphs(content).single.text as TextSpan;
            expect(highlighted.toPlainText(), contains('<svg'));
            final visibleFill = Color.alphaBlend(fill, background);
            for (final (text, ink) in _textInks(highlighted)) {
              if (text.trim().isEmpty) continue;
              expect(
                _contrast(ink, visibleFill),
                greaterThanOrEqualTo(4.5),
                reason: 'legacy=$legacy wallpaper=$wallpaper text=$text',
              );
            }
          }
        }
      },
    );
    testWidgets('real bubble contexts retain contrast, dark=$dark', (
      tester,
    ) async {
      final settings = SettingsProvider(createBusinessTestPreferences());
      await settings.loaded;
      addTearDown(settings.dispose);
      for (final sample in [
        (
          ChatMessageBackgroundStyle.defaultStyle,
          1.0,
          MarkstreamBackdrop.wallpaper,
        ),
        (
          ChatMessageBackgroundStyle.frosted,
          .66,
          MarkstreamBackdrop.frostedBubble,
        ),
        (ChatMessageBackgroundStyle.frosted, .2, MarkstreamBackdrop.wallpaper),
        (ChatMessageBackgroundStyle.solid, .5, MarkstreamBackdrop.wallpaper),
        (
          ChatMessageBackgroundStyle.solid,
          .8,
          MarkstreamBackdrop.frostedBubble,
        ),
        (ChatMessageBackgroundStyle.solid, 1.0, MarkstreamBackdrop.solidBubble),
      ]) {
        final (style, opacity, expected) = sample;
        final overrides = ChatBubbleStyleOverrides(
          frostedOpacity: opacity,
          solidOpacity: opacity,
        );
        await settings.setChatMessageBackgroundStyle(style);
        await settings.setChatBubbleStyleOverrides(overrides);
        final user = style == ChatMessageBackgroundStyle.defaultStyle;
        for (final mask in [0.0, 1.0, 2.0]) {
          await settings.setChatBackgroundMaskStrength(mask);
          final code = await _mount(tester, settings, scheme, user: user);
          expect(code.theme.backdrop, expected);
          final comment = _spans(await _highlight(code))
              .firstWhere((s) => s.style?.fontStyle == FontStyle.italic)
              .style!
              .color!;
          final bubble = user
              ? scheme.primary.withValues(alpha: dark ? .15 : .08)
              : resolveBubbleStyle(
                  scheme,
                  scheme.brightness,
                  style,
                  overrides,
                ).background;
          for (final wallpaper in [Colors.black, Colors.white, Colors.grey]) {
            final background = Color.alphaBlend(
              code.theme.colors.fillBlock,
              Color.alphaBlend(bubble, wallpaper),
            );
            final reason = '$sample mask=$mask wallpaper=$wallpaper';
            expect(
              _contrast(code.theme.colors.ink, background),
              greaterThanOrEqualTo(7),
              reason: reason,
            );
            expect(
              _contrast(comment, background),
              greaterThanOrEqualTo(4.5),
              reason: reason,
            );
            expect(
              _contrast(code.theme.table.body.color!, background),
              greaterThanOrEqualTo(4.5),
              reason: reason,
            );
            expect(
              _contrast(code.theme.colors.ink3, background),
              greaterThanOrEqualTo(3),
              reason: reason,
            );
          }
        }
      }
    });

    for (final (name, backgroundArgb, textArgb) in [
      ('background-only', dark ? 0xffffffff : 0xff000000, null),
      ('text-only', null, dark ? 0xff000000 : 0xffffffff),
      ('gray-777', 0xff777777, 0xff000000),
      ('gray-999', 0xff999999, 0xff000000),
      ('blue', 0xff1e40af, 0xffffffff),
      ('amber', 0xffc57d22, 0xff000000),
    ]) {
      testWidgets('bubble overrides keep modern code readable, '
          'dark=$dark colors=$name', (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        await settings.setUseLegacyCodeBlockStyle(false);
        for (final style in [
          ChatMessageBackgroundStyle.frosted,
          ChatMessageBackgroundStyle.solid,
        ]) {
          await settings.setChatMessageBackgroundStyle(style);
          for (final opacity in [0.0, .12, .66, 1.0]) {
            final overrides = ChatBubbleStyleOverrides(
              backgroundArgbLight: backgroundArgb,
              backgroundArgbDark: backgroundArgb,
              textArgbLight: textArgb,
              textArgbDark: textArgb,
              frostedOpacity: opacity,
              solidOpacity: opacity,
            );
            await settings.setChatBubbleStyleOverrides(overrides);
            for (final wallpaper in [false, true]) {
              final code = await _mount(
                tester,
                settings,
                scheme,
                wallpaper: wallpaper,
                source: '- Item\n\n$_source',
              );
              final bodyInk = textArgb == null
                  ? scheme.onSurface
                  : Color(textArgb);
              expect(code.theme.body.color, bodyInk);
              final surface = tester.widget<Container>(
                find.byKey(const ValueKey('markstream-code-surface')),
              );
              final fill = (surface.decoration! as BoxDecoration).color!;
              final bubble = resolveBubbleStyle(
                scheme,
                scheme.brightness,
                style,
                overrides,
              ).background;
              final highlighted =
                  renderParagraphs(
                        find.byType(MarkstreamCodeContent),
                      ).single.text
                      as TextSpan;
              expect(highlighted.toPlainText(), '// comment\nfinal count = 1;');
              final inks = _textInks(highlighted).toList();
              final plainInk = inks
                  .firstWhere((s) => s.$1.contains('count'))
                  .$2;
              final comment = inks
                  .firstWhere((s) => s.$1.contains('// comment'))
                  .$2;
              expect(
                tester.widget<Text>(find.text('•')).style!.color,
                (wallpaper ? bodyInk : scheme.onSurface).withValues(
                  alpha: code.theme.colors.ink3.a,
                ),
              );
              for (final underlay in [Colors.black, Colors.white]) {
                final background = Color.alphaBlend(
                  fill,
                  Color.alphaBlend(bubble, underlay),
                );
                final reason =
                    '$style opacity=$opacity wallpaper=$wallpaper '
                    'underlay=$underlay';
                expect(
                  _contrast(plainInk, background),
                  greaterThanOrEqualTo(7),
                  reason: reason,
                );
                expect(
                  _contrast(comment, background),
                  greaterThanOrEqualTo(4.5),
                  reason: reason,
                );
                final header = Color.alphaBlend(
                  code.theme.code.chrome.background,
                  background,
                );
                expect(
                  _contrast(code.theme.code.chrome.label.color!, header),
                  greaterThanOrEqualTo(4.5),
                  reason: reason,
                );
                expect(
                  _contrast(code.theme.code.chrome.actionColor, header),
                  greaterThanOrEqualTo(3),
                  reason: reason,
                );
              }
            }
          }
        }
      });
    }

    testWidgets(
      'plain code and inline SVG use their own surfaces, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        await settings.setChatMessageBackgroundStyle(
          ChatMessageBackgroundStyle.frosted,
        );
        await settings.setChatBubbleStyleOverrides(
          const ChatBubbleStyleOverrides(
            backgroundArgbLight: 0xff000000,
            backgroundArgbDark: 0xffffffff,
            frostedOpacity: .12,
          ),
        );
        final svg = Uri.dataFromString(
          '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20">'
          '<rect width="20" height="20" fill="currentColor"/></svg>',
          mimeType: 'image/svg+xml',
        );
        final code = await _mount(
          tester,
          settings,
          scheme,
          source: '![20x20]($svg)\n\n```text\n分镜脚本\n镜头 01-1\n```',
        );
        final rendered =
            renderParagraphs(find.byType(MarkstreamCodeContent)).single.text
                as TextSpan;
        expect(rendered.toPlainText(), '分镜脚本\n镜头 01-1');
        expect(_textInks(rendered).map((s) => s.$2).toSet(), {
          dark ? Colors.white : Colors.black,
        });
        final image = tester.widget<Image>(find.byType(Image).first);
        final provider =
            (image.image as ResizeImage).imageProvider as SvgImageProvider;
        expect(provider.currentColor, scheme.onSurface);
        expect(code.theme.body.color, scheme.onSurface);
      },
    );

    final legacyDetailsStyle = ValueVariant<bool>({false, true});
    testWidgets(
      'inline code and expanded details keep their surface ink, dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(1000, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        await settings.setUseLegacyDetailsBlockStyle(
          legacyDetailsStyle.currentValue!,
        );
        await settings.setChatMessageBackgroundStyle(
          ChatMessageBackgroundStyle.frosted,
        );
        await settings.setChatBackgroundMaskStrength(0);
        await settings.setChatBubbleStyleOverrides(
          const ChatBubbleStyleOverrides(
            backgroundArgbLight: 0xff999999,
            backgroundArgbDark: 0xff666666,
            textArgbLight: 0xffffffff,
            textArgbDark: 0xff000000,
            frostedOpacity: 0,
          ),
        );
        const source = '''Body `inline`

<details open>
<summary>Markdown summary</summary>

Markdown paragraph

### Markdown heading

> Markdown quote

- Markdown item
- [x] Markdown done

</details>

<div><details open><summary>HTML summary</summary><p>HTML paragraph</p><h3>HTML heading</h3><blockquote>HTML quote</blockquote><ul><li>HTML item</li></ul></details></div>

```text
Code
```
''';
        final code = await _mount(tester, settings, scheme, source: source);
        final inlineInk = tester
            .widget<Text>(find.text('inline'))
            .style!
            .color!;
        final details = tester.widgetList<MarkstreamDetailsBlock>(
          find.byType(MarkstreamDetailsBlock),
        );
        expect(details, hasLength(2));
        final paragraphs = renderParagraphs(
          find.byType(MarkstreamDetailsBlock),
        );
        for (final underlay in [Colors.black, Colors.white]) {
          expect(
            _contrast(
              inlineInk,
              Color.alphaBlend(code.theme.inlineCode.backgroundColor, underlay),
            ),
            greaterThanOrEqualTo(4.5),
          );
          final background = Color.alphaBlend(
            code.theme.details.backgroundColor,
            underlay,
          );
          for (final label in [
            'Markdown summary',
            'Markdown paragraph',
            'Markdown heading',
            'Markdown quote',
            'Markdown item',
            'HTML summary',
            'HTML paragraph',
            'HTML heading',
            'HTML quote',
            'HTML item',
          ]) {
            final span =
                paragraphs
                        .firstWhere((p) => p.text.toPlainText().contains(label))
                        .text
                    as TextSpan;
            final ink = _textInks(span).firstWhere((s) => s.$1 == label).$2;
            expect(
              _contrast(ink, background),
              greaterThanOrEqualTo(4.5),
              reason: '$label underlay=$underlay',
            );
          }
          final done =
              paragraphs
                      .firstWhere(
                        (p) => p.text.toPlainText() == 'Markdown done',
                      )
                      .text
                  as TextSpan;
          expect(
            _contrast(_textInks(done).single.$2, background),
            greaterThanOrEqualTo(3),
          );
        }
        expect(code.theme.body.color, dark ? Colors.black : Colors.white);
      },
      variant: legacyDetailsStyle,
    );

    final detailsBackings = ValueVariant({
      (wallpaper: false, customBubble: true),
      (wallpaper: true, customBubble: false),
      (wallpaper: true, customBubble: true),
    });
    testWidgets(
      'details text stays readable over a contrasting backing, dark=$dark',
      (tester) async {
        final (wallpaper: wallpaper, customBubble: customBubble) =
            detailsBackings.currentValue!;
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await settings.loaded;
        if (wallpaper) {
          await settings.setChatBackgroundMaskStrength(0);
        }
        if (customBubble) {
          await settings.setChatMessageBackgroundStyle(
            ChatMessageBackgroundStyle.solid,
          );
          await settings.setChatBubbleStyleOverrides(
            ChatBubbleStyleOverrides(
              backgroundArgbLight: 0xff000000,
              backgroundArgbDark: 0xffffffff,
              textArgbLight: 0xffffffff,
              textArgbDark: 0xff000000,
              solidOpacity: wallpaper ? 0 : 1,
            ),
          );
        }
        await _mount(
          tester,
          settings,
          scheme,
          wallpaper: wallpaper,
          source: '''
<details open>
<summary>Summary</summary>

Expanded

- [x] Completed

[Link](https://example.test)

</details>

```text
Code
```
''',
        );
        final details = find.byType(MarkstreamDetailsBlock);
        final backing = dark ? Colors.white : Colors.black;
        for (final legacy in [false, true]) {
          await settings.setUseLegacyDetailsBlockStyle(legacy);
          await tester.pumpAndSettle();
          final block = tester.widget<MarkstreamDetailsBlock>(details);
          final background = Color.alphaBlend(
            block.theme.details.backgroundColor,
            backing,
          );
          final paragraphs = renderParagraphs(details);
          expect(paragraphs, hasLength(4));
          for (final paragraph in paragraphs) {
            final (label, ink) = _textInks(paragraph.text as TextSpan).single;
            expect(
              _contrast(ink, background),
              greaterThanOrEqualTo(label == 'Completed' ? 3.0 : 4.5),
              reason:
                  '$label on ${detailsBackings.currentValue} legacy=$legacy',
            );
          }
        }
      },
      variant: detailsBackings,
    );

    testWidgets(
      'legacy inline code follows the ink of its bubble or block, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        addTearDown(settings.dispose);
        await settings.loaded;
        await settings.setUseLegacyInlineCodeStyle(true);
        await settings.setChatMessageBackgroundStyle(
          ChatMessageBackgroundStyle.solid,
        );
        const overrides = ChatBubbleStyleOverrides(
          backgroundArgbLight: 0xff000000,
          textArgbLight: 0xffffffff,
          backgroundArgbDark: 0xffffffff,
          textArgbDark: 0xff000000,
        );
        const source = '''
`bubble`

| Header |
| --- |
| `table` |

<details open>
<summary>More</summary>

`details`

</details>

```text
fenced
```
''';
        final bubbleInk = dark ? Colors.black : Colors.white;
        final bubbleFill = dark ? Colors.white : Colors.black;
        for (final (exporting, visible, opacity) in const [
          (false, true, 1.0),
          (true, true, 1.0),
          (true, false, 1.0),
          (true, true, 0.0),
        ]) {
          await settings.setShowAssistantBodyBubble(visible);
          await settings.setChatBubbleStyleOverrides(
            overrides.copyWith(solidOpacity: () => opacity),
          );
          final code = await _mount(
            tester,
            settings,
            scheme,
            wallpaper: !exporting,
            exporting: exporting,
            source: source,
          );
          final paintedBubble = visible && opacity == 1;
          for (final (label, ink, surface) in [
            (
              'bubble',
              paintedBubble ? bubbleInk : scheme.onSurface,
              paintedBubble ? bubbleFill : scheme.surface,
            ),
            (
              'table',
              code.theme.colors.ink,
              code.theme.table.bodyBackgroundColor,
            ),
            (
              'details',
              code.theme.colors.ink,
              code.theme.details.backgroundColor,
            ),
          ]) {
            final capsule = tester.widget<InlineCodeCapsule>(
              find.byWidgetPredicate(
                (w) => w is InlineCodeCapsule && w.text == label,
              ),
            );
            final reason =
                '$label exporting=$exporting visible=$visible opacity=$opacity';
            expect(capsule.style.color, ink, reason: reason);
            expect(
              _contrast(
                ink,
                Color.alphaBlend(capsule.backgroundColor, surface),
              ),
              greaterThanOrEqualTo(4.5),
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'custom bubble colors pair modern ink, syntax and opaque capture, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        await settings.setUseLegacyCodeBlockStyle(false);
        const overrides = ChatBubbleStyleOverrides(
          backgroundArgbLight: 0xff000000,
          textArgbLight: 0xffffffff,
          backgroundArgbDark: 0xffffffff,
          textArgbDark: 0xff000000,
        );
        await settings.setChatBubbleStyleOverrides(overrides);
        MarkstreamTheme? captureTheme;
        for (final style in [
          ChatMessageBackgroundStyle.frosted,
          ChatMessageBackgroundStyle.solid,
        ]) {
          await settings.setChatMessageBackgroundStyle(style);
          for (final wallpaper in [false, true]) {
            final code = await _mount(
              tester,
              settings,
              scheme,
              wallpaper: wallpaper,
            );
            final customInk = dark ? Colors.black : Colors.white;
            expect(code.theme.body.color, customInk);
            expect(
              code.theme.code.text.color,
              wallpaper
                  ? (dark ? Colors.white : Colors.black)
                  : scheme.onSurface,
            );
            expect(code.theme.brightness, scheme.brightness);
            expect(code.theme.colors.fillBlockOpaque.a, 1);
            final bubble = resolveBubbleStyle(
              scheme,
              scheme.brightness,
              style,
              overrides,
            ).background;
            final keyword = _spans(await _highlight(code))
                .firstWhere(
                  (s) => s.toPlainText() == 'final' && s.style?.color != null,
                )
                .style!
                .color!;
            for (final underlay in [Colors.black, Colors.white]) {
              final background = Color.alphaBlend(
                code.theme.colors.fillBlock,
                Color.alphaBlend(bubble, underlay),
              );
              final codeBackground = Color.alphaBlend(
                code.theme.code.backgroundColor,
                Color.alphaBlend(bubble, underlay),
              );
              expect(
                _contrast(code.theme.colors.ink, background),
                greaterThanOrEqualTo(7),
              );
              expect(
                _contrast(keyword, codeBackground),
                greaterThanOrEqualTo(4.5),
              );
              expect(
                _contrast(code.theme.table.body.color!, background),
                greaterThanOrEqualTo(4.5),
              );
            }
            if (wallpaper) captureTheme = code.theme;
          }
        }
        final exported = await _mount(
          tester,
          settings,
          scheme,
          exporting: true,
        );
        expect(exported.theme.backdrop, MarkstreamBackdrop.plain);
        expect(exported.theme.brightness, scheme.brightness);
        expect(exported.theme.colors.ink, scheme.onSurface);
        expect(
          exported.theme.colors.fillBlock,
          MarkstreamTheme.fromColorScheme(scheme).colors.fillBlock,
        );

        late TableActionContext action;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MarkstreamView(
                source: '| Header |\n| --- |\n| Cell |',
                theme: captureTheme,
                extensions: MarkstreamExtensions(
                  tableExtraActions: (_, value) {
                    action = value;
                    return const [];
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final capture = action.capturePng(1);
        await tester.pump();
        await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(await capture);
          final image = (await codec.getNextFrame()).image;
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          final expected = Color.alphaBlend(
            captureTheme!.colors.fillHead,
            captureTheme.colors.fillBlockOpaque,
          );
          final offset = (3 * image.width + image.width ~/ 2 - 4) * 4;
          expect(
            [for (var i = 0; i < 4; i++) pixels.getUint8(offset + i)],
            [
              (expected.r * 255).round(),
              (expected.g * 255).round(),
              (expected.b * 255).round(),
              255,
            ],
          );
          image.dispose();
          codec.dispose();
        });
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'extension code paths choose the resolved highlighter, dark=$dark',
      (tester) async {
        final settings = SettingsProvider(createBusinessTestPreferences());
        await settings.loaded;
        addTearDown(settings.dispose);
        for (final language in ['html', 'htm', 'rawhtml', 'raw_html', 'xml']) {
          final code = await _mount(
            tester,
            settings,
            scheme,
            source: '```$language\n<!-- comment -->\n<div>text</div>\n```',
          );
          expect(
            code.highlighter,
            same(KelivoCodeHighlighter.forTheme(code.theme)),
          );
          final highlighted = await _highlight(code);
          expect(highlighted.toPlainText(), code.node.code);
          // These aliases already fall back to plain text; keep that behavior.
          if (language != 'html' && language != 'xml') continue;
          final comment = _spans(highlighted)
              .firstWhere((s) => s.style?.fontStyle == FontStyle.italic)
              .style!
              .color!;
          for (final wallpaper in [Colors.black, Colors.white]) {
            expect(
              _contrast(
                comment,
                Color.alphaBlend(code.theme.colors.fillBlock, wallpaper),
              ),
              greaterThanOrEqualTo(4.5),
            );
          }
        }
        final document = const MarkdownParser().parse(
          '```plantuml\nAlice -> Bob\n```',
        );
        final theme = MarkstreamTheme.fromColorScheme(
          scheme,
          backdrop: MarkstreamBackdrop.wallpaper,
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                final plantuml =
                    kelivoMarkdownExtensions.codeBlockBuilders['plantuml']!(
                          context,
                          document.children.single as CodeBlockNode,
                          MarkstreamRenderContext(
                            document: document,
                            theme: theme,
                            streaming: false,
                            buildBlock: (_) => throw StateError('unused'),
                            buildInline: (_, _) => throw StateError('unused'),
                          ),
                        )
                        as PlantUMLBlock;
                // Inspect the real callback without starting a remote SVG request.
                final content =
                    plantuml.codeBuilder!(context) as MarkstreamCodeContent;
                expect(
                  content.highlighter,
                  same(KelivoCodeHighlighter.forTheme(theme)),
                );
                return const SizedBox();
              },
            ),
          ),
        );
      },
    );
  }

  testWidgets('legacy inline code keeps readable ink on a midtone bubble', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setUseLegacyInlineCodeStyle(true);
    const bubbleColor = Color(0xff555555);
    const bodyColor = Color(0xffcccccc);
    await settings.setChatBubbleStyleOverrides(
      const ChatBubbleStyleOverrides(
        backgroundArgbLight: 0xff555555,
        textArgbLight: 0xffcccccc,
        frostedOpacity: .98,
      ),
    );
    expect(_contrast(bodyColor, bubbleColor), greaterThanOrEqualTo(4.5));
    for (final style in [
      ChatMessageBackgroundStyle.solid,
      ChatMessageBackgroundStyle.frosted,
    ]) {
      await settings.setChatMessageBackgroundStyle(style);
      for (final wallpaper in [false, true]) {
        final code = await _mount(
          tester,
          settings,
          ThemePalettes.defaultPalette.light,
          wallpaper: wallpaper,
          source: '`inline`\n\n$_source',
        );
        final capsule = tester.widget<InlineCodeCapsule>(
          find.byType(InlineCodeCapsule),
        );
        expect(capsule.style.color, code.theme.colors.ink);
        final bubble = bubbleColor.withValues(
          alpha: style == ChatMessageBackgroundStyle.solid ? 1 : .98,
        );
        for (final wallpaperColor in [Colors.white, Colors.black]) {
          final background = Color.alphaBlend(
            capsule.backgroundColor,
            Color.alphaBlend(bubble, wallpaperColor),
          );
          expect(
            _contrast(capsule.style.color!, background),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    }
  });

  testWidgets('legacy code prefers ink readable across a translucent bubble', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setUseLegacyInlineCodeStyle(true);
    await settings.setChatMessageBackgroundStyle(
      ChatMessageBackgroundStyle.frosted,
    );
    final scheme = ThemePalettes.defaultPalette.light;
    for (final background in [0xff303030, null]) {
      final overrides = ChatBubbleStyleOverrides(
        backgroundArgbLight: background,
        textArgbLight: 0xffffffff,
        frostedOpacity: .70,
      );
      await settings.setChatBubbleStyleOverrides(overrides);
      final code = await _mount(
        tester,
        settings,
        scheme,
        source: '`inline`\n\n$_source',
      );
      final capsule = tester.widget<InlineCodeCapsule>(
        find.byType(InlineCodeCapsule),
      );
      expect(capsule.style.color, code.theme.colors.ink);
      final bubble = resolveBubbleStyle(
        scheme,
        scheme.brightness,
        ChatMessageBackgroundStyle.frosted,
        overrides,
      ).background;
      for (final wallpaper in [Colors.black, Colors.white]) {
        final surface = Color.alphaBlend(
          capsule.backgroundColor,
          Color.alphaBlend(bubble, wallpaper),
        );
        expect(
          _contrast(capsule.style.color!, surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  testWidgets('legacy inline code keeps readable ink on a dark export card', (
    tester,
  ) async {
    final settings = SettingsProvider(createBusinessTestPreferences());
    addTearDown(settings.dispose);
    await settings.loaded;
    await settings.setUseLegacyInlineCodeStyle(true);
    await settings.setChatMessageBackgroundStyle(
      ChatMessageBackgroundStyle.solid,
    );
    const overrides = ChatBubbleStyleOverrides(
      backgroundArgbDark: 0xff181818,
      textArgbDark: 0xff999999,
      solidOpacity: .10,
    );
    await settings.setChatBubbleStyleOverrides(overrides);
    final scheme = ThemePalettes.defaultPalette.dark;
    final card = AppSemanticColors.dark(scheme).surfaceCard;
    final code = await _mount(
      tester,
      settings,
      scheme,
      exporting: true,
      wallpaper: false,
      canvasColor: card,
      source: '`inline`\n\n$_source',
    );
    final capsule = tester.widget<InlineCodeCapsule>(
      find.byType(InlineCodeCapsule),
    );
    final bubble = resolveBubbleStyle(
      scheme,
      scheme.brightness,
      ChatMessageBackgroundStyle.solid,
      overrides,
    ).background;
    final surface = Color.alphaBlend(
      capsule.backgroundColor,
      Color.alphaBlend(bubble, card),
    );
    expect(capsule.style.color, code.theme.colors.ink);
    expect(_contrast(capsule.style.color!, surface), greaterThanOrEqualTo(4.5));
  });

  testWidgets(
    'custom background changes notify even when surface kind stays equal',
    (tester) async {
      final background = ValueNotifier(Colors.black);
      addTearDown(background.dispose);
      var builds = 0;
      Color? resolved;
      final child = Builder(
        builder: (context) {
          builds++;
          resolved = MarkdownSurfaceScope.maybeOf(context)?.backgroundColor;
          return const SizedBox();
        },
      );
      await tester.pumpWidget(
        ValueListenableBuilder<Color>(
          valueListenable: background,
          builder: (_, color, _) => MarkdownSurfaceScope(
            kind: MarkdownSurfaceKind.solid,
            backgroundColor: color,
            hasCustomBackground: true,
            child: child,
          ),
        ),
      );
      expect(builds, 1);
      background.value = Colors.white;
      await tester.pump();
      expect(builds, 2);
      expect(resolved, Colors.white);
    },
  );
}
