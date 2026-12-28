import "../../support/business_test_harness.dart";
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:Kelivo/core/database/business_preferences.dart';
import 'package:Kelivo/features/chat/pages/image_viewer_page.dart';
import 'package:Kelivo/core/models/quote_ref.dart';
import 'package:Kelivo/features/chat/widgets/quote_chip.dart';
import 'package:Kelivo/shared/markdown/quote_syntax.dart';
import '../../support/markdown_render_helpers.dart';
import 'package:Kelivo/shared/markdown/markdown_with_code_highlight.dart';
import 'package:Kelivo/shared/widgets/export_capture_scope.dart';
import 'package:Kelivo/shared/widgets/mermaid_image_cache.dart';
import 'package:Kelivo/core/providers/settings_provider.dart';
import 'package:Kelivo/icons/lucide_adapter.dart';
import 'package:Kelivo/l10n/app_localizations.dart';
import 'package:Kelivo/theme/palettes.dart';
import 'package:Kelivo/theme/theme_factory.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_math_fork/tex.dart' show TexEncoderExt;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:markstream/markstream.dart';
import 'package:Kelivo/shared/markdown/highlight_adapter.dart';
import 'package:Kelivo/shared/markdown/diagram_code_blocks.dart';
import 'package:Kelivo/shared/widgets/snackbar.dart';
import 'package:Kelivo/shared/widgets/ios_tactile.dart';
import 'package:Kelivo/shared/widgets/ios_settings_rows.dart';
import 'package:Kelivo/shared/widgets/ios_text_button.dart';

import 'package:provider/provider.dart';

const _wideTableHeader =
    '| First checkpoint | Estimated distance | Expected duration | Trail difficulty | Supplies available |\n'
    '| --- | --- | --- | --- | --- |\n';

TableNode _tableFromRows(List<List<String>> values) {
  var offset = 0;
  final rows = <TableRowNode>[];
  for (var row = 0; row < values.length; row++) {
    final start = offset;
    final cells = <TableCellNode>[];
    for (final text in values[row]) {
      final span = SourceSpan(offset, offset + text.length);
      offset += text.length;
      cells.add(
        TableCellNode(
          span: span,
          children: [TextNode(span: span, text: text)],
        ),
      );
    }
    rows.add(
      TableRowNode(
        span: SourceSpan(start, offset),
        children: cells,
        header: row == 0,
      ),
    );
  }
  return TableNode(
    span: SourceSpan(0, offset),
    children: rows,
    alignments: List.filled(values.first.length, TableAlignment.none),
  );
}

Finder _action(MarkstreamActionKind kind) => find.byWidgetPredicate(
  (widget) => widget is MarkstreamActionButton && widget.action.kind == kind,
);

Finder _codeHeader(bool expanded) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.key == const ValueKey('markstream-code-toggle') &&
      widget.properties.expanded == expanded,
);

Finder _codeTextFinder() => find.descendant(
  of: find.byType(MarkstreamCodeContent),
  matching: find.byWidgetPredicate(
    (widget) => widget is Text && widget.textSpan != null,
  ),
);

Finder _findMathWidget() {
  return find.byType(Math);
}

List<Math> _mathWidgets(WidgetTester tester) {
  return tester.widgetList<Math>(_findMathWidget()).toList();
}

List<String> _encodedMathTex(WidgetTester tester) {
  return _mathWidgets(
    tester,
  ).map((widget) => widget.ast?.greenRoot.encodeTeX() ?? '').toList();
}

List<WidgetSpan> _collectWidgetSpans(InlineSpan span) {
  final spans = <WidgetSpan>[];
  if (span is WidgetSpan) spans.add(span);
  final children = span is TextSpan ? span.children : null;
  if (children == null) return spans;
  for (final child in children) {
    spans.addAll(_collectWidgetSpans(child));
  }
  return spans;
}

List<WidgetSpan> _widgetSpansFromRichText(WidgetTester tester) {
  final spans = <WidgetSpan>[];
  for (final richText in markdownParagraphs(tester)) {
    spans.addAll(_collectWidgetSpans(richText.text));
  }
  return spans;
}

class _ResolvedTextSpan {
  const _ResolvedTextSpan(this.text, this.style);

  final String text;
  final TextStyle style;
}

List<_ResolvedTextSpan> _collectResolvedTextSpans(
  InlineSpan span, [
  TextStyle? inheritedStyle,
]) {
  if (span is! TextSpan) return const [];

  final effectiveStyle =
      inheritedStyle?.merge(span.style) ?? span.style ?? const TextStyle();
  final spans = <_ResolvedTextSpan>[];
  final text = span.text;
  if (text != null && text.isNotEmpty) {
    spans.add(_ResolvedTextSpan(text, effectiveStyle));
  }
  final children = span.children;
  if (children != null) {
    for (final child in children) {
      spans.addAll(_collectResolvedTextSpans(child, effectiveStyle));
    }
  }
  return spans;
}

List<_ResolvedTextSpan> _resolvedTextSpansFromRichText(WidgetTester tester) {
  final spans = <_ResolvedTextSpan>[];
  for (final richText in markdownParagraphs(tester)) {
    spans.addAll(_collectResolvedTextSpans(richText.text));
  }
  return spans;
}

List<RenderParagraph> _paragraphsWith(
  Pattern pattern, {
  bool contains = false,
}) {
  final result = <RenderParagraph>[];
  void visit(RenderObject object) {
    if (object is RenderParagraph) {
      final text = object.text.toPlainText();
      if (contains ? text.contains(pattern) : text == pattern) {
        result.add(object);
      }
    }
    object.visitChildren(visit);
  }

  for (final element in find.byType(MarkstreamView).evaluate()) {
    visit(element.findRenderObject()!);
  }
  return result;
}

RenderParagraph _paragraphContaining(String text) =>
    _paragraphsWith(text, contains: true).first;

class _HighlightFixture extends StatelessWidget {
  const _HighlightFixture(
    this.source, {
    required this.language,
    required this.theme,
    this.enableHighlight = true,
  });
  final String source, language;
  final Map<String, TextStyle> theme;
  final bool enableHighlight;
  @override
  Widget build(BuildContext context) => MarkstreamCodeContent(
    node: CodeBlockNode(
      span: SourceSpan(0, source.length),
      children: [TextNode(span: SourceSpan(0, source.length), text: source)],
      info: language,
    ),
    theme: MarkstreamTheme.fromColorScheme(Theme.of(context).colorScheme),
    highlighter: const KelivoCodeHighlighter(),
    highlight: enableHighlight,
  );
}

const _transparentPngDataUrl =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
    'hgGAWjR9awAAAABJRU5ErkJggg==';

const _transparentPngBytes = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0xDA,
  0x63,
  0x64,
  0xFE,
  0xCF,
  0x50,
  0x0F,
  0x00,
  0x03,
  0x86,
  0x01,
  0x80,
  0x5A,
  0x34,
  0x7D,
  0x6B,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

const _secondPngBytes = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0xDA,
  0x63,
  0xFC,
  0xCF,
  0xC0,
  0xF0,
  0x9F,
  0x81,
  0x81,
  0x01,
  0x00,
  0x07,
  0x18,
  0x02,
  0x03,
  0x51,
  0xBA,
  0xC4,
  0xDD,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

List<int> _displayedImageBytes(WidgetTester tester) {
  final image = tester.widget<Image>(find.byType(Image));
  final provider = image.image;
  expect(provider, isA<MemoryImage>());
  return (provider as MemoryImage).bytes;
}

Finder _findSoftHorizontalRule() {
  return find.byKey(const ValueKey('markstream-rule'));
}

String _nestedDetailsHtml(int levels) {
  final out = StringBuffer();
  for (var i = 1; i <= levels; i++) {
    out.writeln('<details>');
    out.writeln('<summary>L$i</summary>');
  }
  out.write('deep-body');
  for (var i = 0; i < levels; i++) {
    out.write('</details>');
    if (i < levels - 1) out.writeln();
  }
  return out.toString();
}

Widget _markdownHarness(
  String text, {
  double? width,
  bool streaming = false,
  BusinessPreferences? businessPreferences,
  void Function(String id)? onCitationTap,
  String? Function(String id)? citationIndexResolver,
  ThemeData? theme,
  ThemeData? darkTheme,
  ThemeMode? themeMode,
}) {
  return ChangeNotifierProvider(
    create: (_) => SettingsProvider(
      businessPreferences ?? createBusinessTestPreferences(),
    ),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: theme,
      darkTheme: darkTheme,
      themeMode: themeMode,
      builder: (_, child) => AppSnackBarOverlay(child: child!),
      home: Scaffold(
        body: width == null
            ? MarkdownWithCodeHighlight(
                text: text,
                streaming: streaming,
                onCitationTap: onCitationTap,
                citationIndexResolver: citationIndexResolver,
              )
            : Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: MarkdownWithCodeHighlight(
                    text: text,
                    streaming: streaming,
                    onCitationTap: onCitationTap,
                    citationIndexResolver: citationIndexResolver,
                  ),
                ),
              ),
      ),
    ),
  );
}

void _overrideMarkdownTablePlatform(TargetPlatform platform) {
  debugDefaultTargetPlatformOverride = platform;
}

Widget _streamingMarkdownHarness(
  ValueListenable<String> text, {
  double? width,
  BusinessPreferences? businessPreferences,
}) {
  return ChangeNotifierProvider(
    create: (_) => SettingsProvider(
      businessPreferences ?? createBusinessTestPreferences(),
    ),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ValueListenableBuilder<String>(
          valueListenable: text,
          builder: (context, value, _) {
            final child = MarkdownWithCodeHighlight(
              text: value,
              streaming: true,
            );
            return width == null
                ? child
                : Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(width: width, child: child),
                  );
          },
        ),
      ),
    ),
  );
}

Widget _settingsHarness({
  required Widget child,
  required void Function(SettingsProvider settings) onSettingsReady,
}) {
  return ChangeNotifierProvider(
    create: (_) {
      final settings = SettingsProvider(createBusinessTestPreferences());
      onSettingsReady(settings);
      return settings;
    },
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('original source survives late syntax and file image paths', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('markdown-stream-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/a b.png');
    file.writeAsBytesSync(_transparentPngBytes);
    final source = ValueNotifier('Paragraph **bold**');
    addTearDown(source.dispose);
    await tester.pumpWidget(_streamingMarkdownHarness(source, width: 360));
    await tester.pumpAndSettle();
    source.value += '\r\n\r\nNext ![alt](${file.path}';
    await tester.pumpAndSettle();
    source.value += ')';
    await tester.pumpAndSettle();
    final markdown = tester
        .widgetList<MarkstreamView>(find.byType(MarkstreamView))
        .map((widget) => widget.source)
        .join('\n\n');
    expect(markdown, source.value);
    expect(find.byType(Image), findsOneWidget);
    source.value += '\n\n<details><summary>更多</summary>隐藏</details>';
    await tester.pumpAndSettle();
    expect(_paragraphsWith('更多', contains: false), hasLength(1));
    source.value = 'Replacement **bold**';
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(_paragraphsWith('更多', contains: false), isEmpty);
    expect(
      _paragraphContaining('Replacement').text.toPlainText(),
      'Replacement bold',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'root fences retain body whitespace while streaming and after closure',
    (tester) async {
      for (final (source, body) in [
        ('```text\n', ''),
        ('```text\nx \n\n', 'x \n\n'),
        ('```text\nx \n\n```', 'x \n\n'),
      ]) {
        await tester.pumpWidget(_markdownHarness(source, streaming: true));
        expect(
          tester
              .widget<MarkstreamCodeContent>(find.byType(MarkstreamCodeContent))
              .node
              .code,
          body,
        );
        expect(
          tester.widget<MarkstreamView>(find.byType(MarkstreamView)).source,
          source,
        );
      }
    },
  );

  for (final language in ['SVG', 'xml']) {
    for (final streaming in [false, true]) {
      testWidgets(
        '$language displays an inline image and switches to source ($streaming)',
        (tester) async {
          MermaidImageCache.clear();
          addTearDown(MermaidImageCache.clear);
          addTearDown(() => debugMermaidBitmapRenderOverride = null);
          const source = '<svg viewBox="0 0 20 20"><circle r="5" /></svg>';
          String? rendered;
          debugMermaidBitmapRenderOverride = (code, dark, vars) async {
            rendered = code;
            return MermaidBitmapRenderResult.success(
              Uint8List.fromList(_transparentPngBytes),
            );
          };
          await tester.pumpWidget(
            _markdownHarness(
              '```$language\n$source\n```',
              width: 320,
              streaming: streaming,
            ),
          );
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pumpAndSettle();
          final context = tester.element(
            find.byType(MarkdownWithCodeHighlight),
          );
          final l10n = AppLocalizations.of(context)!;
          expect(rendered?.trim(), source);
          expect(find.byType(Image), findsOneWidget);
          expect(find.byTooltip(l10n.codeBlockPreviewButton), findsNothing);
          await tester.tap(find.text(l10n.mermaidCodeTab));
          await tester.pumpAndSettle();
          final code = tester.widget<MarkstreamCodeContent>(
            find.byType(MarkstreamCodeContent),
          );
          expect(code.node.code.trim(), source);
          expect(normalizeCodeLanguage(code.node.info), 'xml');
          await tester.tap(find.text(l10n.mermaidImageTab));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(Image));
          await tester.pumpAndSettle();
          expect(find.byType(ImageViewerPage), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('ordinary XML keeps its source without a graphical preview', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('```xml\n<config><name>Kelivo</name></config>\n```'),
    );
    await tester.pump();
    expect(find.byType(MarkstreamCodeContent), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    final context = tester.element(find.byType(MarkdownWithCodeHighlight));
    expect(
      find.byTooltip(AppLocalizations.of(context)!.codeBlockPreviewButton),
      findsNothing,
    );
  });

  testWidgets(
    'native paragraphs preserve surrogate pairs without source rewrites',
    (tester) async {
      final value = '${'a' * 17}\u{1F600}${'b' * 20}';
      await tester.pumpWidget(_markdownHarness(value, width: 180));
      expect(
        tester.widget<MarkstreamView>(find.byType(MarkstreamView)).source,
        value,
      );
      expect(_paragraphContaining(value).text.toPlainText(), value);
      expect(tester.takeException(), isNull);
    },
  );

  test('markdown table CSV export escapes boundary cell values', () {
    final csv = tableToCsv(
      _tableFromRows([
        ['Name', 'Note', 'Multiline'],
        ['Alice', 'plain', 'first\nsecond'],
        ['Bob, Jr.', 'said "hello"', ''],
      ]),
    );

    expect(
      csv,
      'Name,Note,Multiline\r\n'
      'Alice,plain,"first\nsecond"\r\n'
      '"Bob, Jr.","said ""hello""",',
    );
  });

  test('markdown table markdown copy keeps pipe table syntax', () {
    final markdown = toMarkdown(
      _tableFromRows([
        ['Name', 'Note', 'Multiline'],
        ['Alice', 'plain', 'first\nsecond'],
        ['Bob | Jr.', 'said "hello"', ''],
      ]),
    );

    expect(
      markdown,
      '| Name | Note | Multiline |\n'
      '| --- | --- | --- |\n'
      '| Alice | plain | first<br>second |\n'
      '| Bob \\| Jr\\. | said "hello" |  |',
    );
  });

  testWidgets(
    'MarkdownWithCodeHighlight renders markdown horizontal rule markers',
    (tester) async {
      for (final marker in ['---', '***', '___']) {
        await tester.pumpWidget(
          _markdownHarness('Before\n\n$marker\n\nAfter', width: 360),
        );
        await tester.pump();

        expect(
          _findSoftHorizontalRule(),
          findsOneWidget,
          reason: '$marker should render as a horizontal rule',
        );
        expect(
          _paragraphsWith(marker, contains: true),
          isEmpty,
          reason: '$marker should not remain as visible marker text',
        );
        expect(_paragraphsWith('Before', contains: true), hasLength(1));
        expect(_paragraphsWith('After', contains: true), hasLength(1));
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps non-hr asterisks out of horizontal rules',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
* list item

Inline ***strong emphasis*** text.

```markdown
***
```
''', width: 360),
      );
      await tester.pump();

      expect(_findSoftHorizontalRule(), findsNothing);
      expect(_paragraphsWith('list item', contains: true), hasLength(1));
      expect(_paragraphsWith('strong emphasis', contains: true), hasLength(1));
      expect(
        find.descendant(
          of: find.byType(MarkstreamCodeContent),
          matching: find.textContaining('***'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders grouped raw citation metadata as separate capsules',
    (tester) async {
      final tapped = <String>[];

      await tester.pumpWidget(
        _markdownHarness(
          '包含 3,000 万毫秒/月 [citation:1:96d0ed, 4:5675a3]',
          width: 360,
          onCitationTap: tapped.add,
        ),
      );
      await tester.pump();

      expect(_paragraphsWith('1', contains: false), hasLength(1));
      expect(_paragraphsWith('4', contains: false), hasLength(1));
      expect(_paragraphsWith('citation:1:96d0ed', contains: true), isEmpty);

      await tester.tap(find.text('1'));
      await tester.tap(find.text('4'));

      expect(tapped, ['96d0ed', '5675a3']);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders shorthand raw citation metadata by index',
    (tester) async {
      final tapped = <String>[];

      await tester.pumpWidget(
        _markdownHarness(
          '参考这个结论 [citation:2]',
          width: 360,
          onCitationTap: tapped.add,
        ),
      );
      await tester.pump();

      expect(_paragraphsWith('2', contains: false), hasLength(1));
      expect(_paragraphsWith('citation:2', contains: true), isEmpty);

      await tester.tap(find.text('2'));

      expect(tapped, ['2']);
    },
  );

  testWidgets('MarkdownWithCodeHighlight keeps citation metadata inside code', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('`[citation:1:96d0ed]`', width: 360),
    );
    await tester.pump();

    expect(_paragraphsWith('citation:1:96d0ed', contains: true), hasLength(1));
    expect(_paragraphsWith('1', contains: false), isEmpty);
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps citation-labeled normal links as links',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('[citation](https://example.com)', width: 360),
      );
      await tester.pump();

      expect(_paragraphsWith('citation', contains: false), hasLength(1));
      expect(_paragraphsWith('https', contains: false), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders cite markers as numbered capsules',
    (tester) async {
      final tapped = <String>[];

      await tester.pumpWidget(
        _markdownHarness(
          '巴黎是法国的首都。[cite:96d0ed] 人口约 210 万。[cite:5675a3][cite:96d0ed]',
          width: 360,
          onCitationTap: tapped.add,
          citationIndexResolver: (id) => {'96d0ed': '1', '5675a3': '4'}[id],
        ),
      );
      await tester.pump();

      expect(_paragraphsWith('1', contains: false), hasLength(2));
      expect(_paragraphsWith('4', contains: false), hasLength(1));
      expect(_paragraphsWith('cite:96d0ed', contains: true), isEmpty);

      // Capsules must hug their content, not stretch to the full line width.
      final capsuleSize = tester.getSize(
        find
            .ancestor(of: find.text('4'), matching: find.byType(Container))
            .first,
      );
      expect(capsuleSize.width, lessThan(40));
      expect(capsuleSize.height, 18);

      await tester.tap(find.text('4'));
      expect(tapped, ['5675a3']);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders unresolved cite markers as placeholder',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('结论如下。[cite:deadbe]', width: 360),
      );
      await tester.pump();

      expect(_paragraphsWith('?', contains: false), hasLength(1));
      expect(_paragraphsWith('cite:deadbe', contains: true), isEmpty);
    },
  );

  testWidgets('MarkdownWithCodeHighlight keeps cite markers inside code', (
    tester,
  ) async {
    await tester.pumpWidget(_markdownHarness('`[cite:96d0ed]`', width: 360));
    await tester.pump();

    expect(_paragraphsWith('cite:96d0ed', contains: true), hasLength(1));
    expect(_paragraphsWith('?', contains: false), isEmpty);
  });

  testWidgets('MarkdownWithCodeHighlight applies markdown image dimensions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('![42x24]($_transparentPngDataUrl)', width: 160),
    );
    await tester.pump();

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.width, 42.0);
    expect(image.height, 24.0);
    expect(image.image, isA<ResizeImage>());
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps undimensioned images full width',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('![]($_transparentPngDataUrl)', width: 160),
      );
      await tester.pump();

      final image = tester.widget<Image>(find.byType(Image));
      expect(image.width, 160.0);
      expect(image.height, isNull);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows broken image for invalid source',
    (tester) async {
      await tester.pumpWidget(_markdownHarness('![42x24](missing-image.png)'));
      await tester.pump();

      expect(find.byIcon(Lucide.ImageOff), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    },
  );

  group('full-screen Markdown reader', () {
    final open = find.byIcon(Lucide.Maximize2);
    final viewer = find.byType(InteractiveViewer);
    final more = find.byIcon(Lucide.Ellipsis);

    Future<void> tap(WidgetTester tester, Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    List<bool> watchSystemBars(WidgetTester tester) {
      final hidden = <bool>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      final android = defaultTargetPlatform == TargetPlatform.android;
      final channel = android
          ? const MethodChannel('app.system_bars')
          : SystemChannels.platform;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (android && call.method == 'setImmersive') {
          hidden.add(call.arguments as bool);
        } else if (call.method == 'SystemChrome.setEnabledSystemUIMode') {
          expect(
            call.arguments,
            anyOf('SystemUiMode.immersiveSticky', 'SystemUiMode.edgeToEdge'),
          );
          hidden.add(call.arguments == 'SystemUiMode.immersiveSticky');
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      return hidden;
    }

    testWidgets(
      'code hides system bars until exit and reapplies on resume',
      (tester) async {
        final hidden = watchSystemBars(tester);
        await tester.pumpWidget(_markdownHarness('~~~text\nhello\n~~~'));
        await tester.pumpAndSettle();
        expect(hidden, isEmpty);
        await tap(tester, open);
        await tap(tester, find.byIcon(LucideIcons.rotateCwSquare));
        await tap(tester, more);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(hidden, [true]);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(hidden, [true, true]);
        await tap(tester, find.byIcon(Lucide.X));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(hidden, [true, true, false]);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('table regains immersive mode after viewing an image', (
      tester,
    ) async {
      final hidden = watchSystemBars(tester);
      await tester.pumpWidget(
        _markdownHarness(
          '| Image | Text |\n| - | - |\n| ![42x24]($_transparentPngDataUrl) | alpha |',
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      expect(hidden, [true]);
      await tester.tap(find.byType(Image));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewerPage), findsOneWidget);
      expect(hidden, [true, false]);
      await tester.tap(viewer);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(hidden.last, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewerPage), findsNothing);
      expect(hidden.last, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(hidden.last, isFalse);
    });

    testWidgets('rotated content uses freed space without resetting zoom', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 760);
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_markdownHarness('~~~text\n${'a' * 100}\n~~~'));
      await tester.pumpAndSettle();
      await tap(tester, open);
      await tap(tester, find.byIcon(LucideIcons.rotateCwSquare));
      await tap(tester, more);
      await tap(tester, find.byIcon(Lucide.Plus));
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final zoom = transform.value.getMaxScaleOnAxis();
      // A camera cutout still needs protection after the bars disappear.
      tester.view.padding = const FakeViewPadding(top: 30);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(viewer).dy, closeTo(30, .01));
      expect(tester.getBottomRight(viewer).dy, closeTo(760 - 14, .01));
      expect(transform.value.getMaxScaleOnAxis(), closeTo(zoom, .001));
      // Android 9 and 10 can report just the cutout, with no bar padding.
      tester.view.displayFeatures = const [
        ui.DisplayFeature(
          bounds: Rect.fromLTWH(170, 0, 50, 30),
          type: ui.DisplayFeatureType.cutout,
          state: ui.DisplayFeatureState.unknown,
        ),
      ];
      tester.view.padding = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(viewer).dy, closeTo(30, .01));
      tester.view.resetDisplayFeatures();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(viewer).dy, closeTo(14, .01));
      expect(transform.value.getMaxScaleOnAxis(), closeTo(zoom, .001));
    });

    testWidgets('hiding side navigation keeps the first fitted line visible', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 360);
      tester.view.padding = const FakeViewPadding(top: 24, right: 48);
      addTearDown(tester.view.reset);
      final lines = List.filled(40, 'a' * 57).join('\n');
      await tester.pumpWidget(_markdownHarness('~~~text\n$lines\n~~~'));
      await tester.pumpAndSettle();
      await tap(tester, open);
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final oldZoom = transform.value.getMaxScaleOnAxis();
      expect(transform.value.getTranslation().y, 0);
      tester.view.padding = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(oldZoom));
      expect(transform.value.getTranslation().y, closeTo(0, .01));
    });

    testWidgets(
      'only appends the action and keeps code and page state separate',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 760);
        addTearDown(tester.view.reset);
        const source =
            '~~~text\nname     描述    →   value     12345678901234567890123\nend\n~~~';
        await tester.pumpWidget(_markdownHarness(source, width: 320));
        await tester.pumpAndSettle();
        final header = find.byKey(const ValueKey('markstream-code-header'));
        expect(tester.getSize(header).height, 40);
        expect(
          tester
              .widgetList<IosIconButton>(
                find.descendant(
                  of: header,
                  matching: find.byType(IosIconButton),
                ),
              )
              .map((button) => button.icon),
          [Lucide.Download, Lucide.Copy, Lucide.Maximize2],
        );
        final code = find.byType(MarkstreamCodeContent);
        final node = tester.widget<MarkstreamCodeContent>(code).node;
        await tap(tester, _codeHeader(true));
        await tap(tester, open);
        expect(header, findsNothing);
        final toolbar = find.byType(AppBar);
        expect(toolbar, findsOneWidget);
        final buttons = find.descendant(
          of: toolbar,
          matching: find.byType(IosIconButton),
        );
        expect(buttons, findsNWidgets(5));
        for (final button in tester.widgetList<IosIconButton>(buttons)) {
          expect(button.shape, BoxShape.rectangle);
          expect(button.minSize, greaterThanOrEqualTo(44));
        }
        expect(tester.widget<MarkstreamCodeContent>(code).node, same(node));
        expect(tester.widget<MarkstreamCodeContent>(code).maxLines, isNull);
        final transform = tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!;
        final fit = transform.value.getMaxScaleOnAxis();
        expect(fit, lessThan(1));
        expect(
          tester.getSize(code).width,
          greaterThan(tester.getSize(viewer).width),
        );
        await tester.drag(viewer, const Offset(-150, 0));
        await tester.pumpAndSettle();
        expect(transform.value.getTranslation().x, lessThan(0));

        await tap(tester, find.byIcon(Lucide.WrapText));
        expect(transform.value.getMaxScaleOnAxis(), closeTo(fit, .001));
        expect(
          tester.getSize(code).width * fit,
          closeTo(tester.getSize(viewer).width, .1),
        );
        expect(transform.value.getTranslation().x, closeTo(0, .1));
        await tap(tester, find.byIcon(LucideIcons.rotateCwSquare));
        expect(tester.getSize(code).width, greaterThan(600));
        await tap(tester, more);
        expect(find.byType(IosNavRow), findsNWidgets(2));
        expect(find.bySubtype<InkResponse>(), findsNothing);
        await tap(tester, find.byIcon(Lucide.Plus));
        expect(transform.value.getMaxScaleOnAxis(), closeTo(1.2, .001));
        expect(find.widgetWithText(IosTextButton, '120%'), findsOneWidget);
        await tap(tester, find.text('120%'));
        expect(transform.value.getMaxScaleOnAxis(), 1);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(viewer, findsOneWidget);
        expect(find.byIcon(Lucide.Plus), findsNothing);
        tester.view.physicalSize = const Size(760, 360);
        await tester.pumpAndSettle();
        expect(tester.getSize(code).width, greaterThan(600));
        await tap(tester, find.byIcon(Lucide.X));
        expect(_codeHeader(false), findsOneWidget);
        expect(tester.widget<MarkstreamCodeContent>(code).wrap, isFalse);
        await tap(tester, _codeHeader(false));
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets(
      'wrapping preserves manual zoom and reflows across the visible width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 760);
        addTearDown(tester.view.reset);
        const line =
            'print("this is a line of Python that is wider than the screen")';
        await tester.pumpWidget(
          _markdownHarness('~~~python\nimport sys\n$line\n~~~', width: 320),
        );
        await tester.pumpAndSettle();
        await tap(tester, open);
        final code = find.byType(MarkstreamCodeContent);
        final transform = tester
            .widget<InteractiveViewer>(viewer)
            .transformationController!;
        final wrap = find.byIcon(Lucide.WrapText);
        final originalHeight = tester.getSize(code).height;
        await tap(tester, wrap);
        await tap(tester, more);
        await tap(tester, find.byType(IosTextButton));
        await tap(tester, find.byIcon(Lucide.Plus));
        final zoom = transform.value.getMaxScaleOnAxis();
        expect(zoom, greaterThan(1));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          tester.getSize(code).width * zoom,
          closeTo(tester.getSize(viewer).width, .1),
        );
        expect(tester.getSize(code).height, greaterThan(originalHeight));
        await tap(tester, wrap);
        expect(transform.value.getMaxScaleOnAxis(), closeTo(zoom, .001));
        expect(tester.getSize(code).height, closeTo(originalHeight, .1));
        await tap(tester, wrap);
        expect(transform.value.getMaxScaleOnAxis(), closeTo(zoom, .001));
        expect(
          tester.getSize(code).width * zoom,
          closeTo(tester.getSize(viewer).width, .1),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('pinch and copy use the code snapshot while the reply grows', (
      tester,
    ) async {
      final source = ValueNotifier('~~~text\n  alpha  →  beta');
      addTearDown(source.dispose);
      String? copied;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(_streamingMarkdownHarness(source, width: 320));
      await tester.pumpAndSettle();
      final raw = tester
          .widget<MarkstreamCodeContent>(find.byType(MarkstreamCodeContent))
          .node
          .code;
      await tap(tester, open);
      source.value += '\nthis arrives later\n~~~';
      await tester.pumpAndSettle();
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final fit = transform.value.getMaxScaleOnAxis();
      final center = tester.getCenter(viewer);
      final left = await tester.startGesture(center - const Offset(40, 0));
      final right = await tester.startGesture(center + const Offset(40, 0));
      for (var i = 0; i < 4; i++) {
        await left.moveBy(const Offset(-12, 0));
        await right.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(fit));
      await tap(tester, find.byIcon(Lucide.Copy));
      expect(copied, raw);
      await tester.pump(const Duration(seconds: 4));
      await tap(tester, find.byIcon(Lucide.X));
      expect(
        tester
            .widget<MarkstreamCodeContent>(find.byType(MarkstreamCodeContent))
            .node
            .code,
        contains('arrives later'),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('rotated fling keeps moving on the same screen axis', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 760);
      addTearDown(tester.view.reset);
      final lines = List.filled(45, 'x' * 140).join('\n');
      await tester.pumpWidget(
        _markdownHarness('~~~text\n$lines\n~~~', width: 350),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      await tap(tester, find.byIcon(LucideIcons.rotateCwSquare));
      final code = find.byType(MarkstreamCodeContent);
      final before = tester.getTopLeft(code);
      await tester.fling(viewer, const Offset(0, -120), 1800);
      await tester.pumpAndSettle();
      final after = tester.getTopLeft(code);
      expect(after.dx, closeTo(before.dx, 1));
      expect(after.dy, lessThan(before.dy - 120));
      expect(tester.takeException(), isNull);
    });

    testWidgets('table preserves citation labels and callbacks', (
      tester,
    ) async {
      String? tapped;
      await tester.pumpWidget(
        _markdownHarness(
          '| Topic | Source |\n| - | - |\n| Alpha | [cite:abc] |',
          citationIndexResolver: (id) => id == 'abc' ? '9' : null,
          onCitationTap: (id) => tapped = id,
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      await tap(tester, find.text('9'));
      await tester.pump(const Duration(milliseconds: 350));
      expect(tapped, 'abc');
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves inline message quotes in code and tables', (
      tester,
    ) async {
      final quote = QuoteRef(
        id: 'ref',
        messageId: 'a',
        start: 0,
        end: 3,
        text: 'ABC',
        model: null,
        createdAt: DateTime(2026),
      );
      for (final source in [
        '~~~text\n$quotePlaceholder\n~~~',
        '| A | B |\n| - | - |\n| a | $quotePlaceholder |',
      ]) {
        await tester.pumpWidget(
          _settingsHarness(
            onSettingsReady: (_) {},
            child: QuoteRenderScope(
              source: source,
              quotes: [quote],
              child: MarkdownWithCodeHighlight(text: source),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(QuoteChip), findsOneWidget);
        await tap(tester, open);
        expect(
          tester.widget<QuoteChip>(find.byType(QuoteChip)).quote,
          same(quote),
        );
        await tap(tester, find.byType(QuoteChip));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(find.text(quote.text), findsOneWidget);
        expect(find.text('Jump to source'), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tap(tester, find.byIcon(Lucide.X));
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'adding rows in a rotated table keeps the same reading position',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 760);
        addTearDown(tester.view.reset);
        final rows = List.filled(150, '| alpha | beta |').join('\n');
        await tester.pumpWidget(
          _markdownHarness('| A | B |\n| - | - |\n$rows', width: 320),
        );
        await tester.pumpAndSettle();
        await tap(tester, open);
        await tap(tester, find.byIcon(LucideIcons.rotateCwSquare));
        await tester.drag(viewer, const Offset(4000, 0));
        await tester.pumpAndSettle();
        final table = find.byType(Table);
        final before = tester.getTopLeft(table);
        await tap(tester, _action(MarkstreamActionKind.showMore));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        expect(tester.widget<Table>(table).children, hasLength(140));
        expect(tester.getTopLeft(table).dx, closeTo(before.dx, 1));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('keeps wide table paging and CSV, image and copy actions', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final rows = List.generate(
        45,
        (i) => '| **row$i** | 123 km | 1 hour | easy | water |',
      ).join('\n');
      await tester.pumpWidget(
        _markdownHarness('Prose\n\n$_wideTableHeader$rows', width: 320),
      );
      await tester.pumpAndSettle();
      final table = find.byType(Table);
      final original = tester
          .widget<MarkstreamTableBlock>(find.byType(MarkstreamTableBlock))
          .node;
      await tap(tester, open);
      expect(
        find.byKey(const ValueKey('markdown-mobile-table-toolbar')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('markstream-table-scroll')),
        findsNothing,
      );
      expect(find.byIcon(Lucide.WrapText), findsNothing);
      expect(
        tester
            .widget<MarkstreamTableBlock>(find.byType(MarkstreamTableBlock))
            .node,
        same(original),
      );
      expect(tester.widget<Table>(table).children, hasLength(40));
      expect(
        tester.getSize(table).width,
        greaterThan(tester.getSize(viewer).width),
      );
      await tap(tester, more);
      expect(find.byType(IosNavRow), findsNWidgets(3));
      expect(find.bySubtype<InkResponse>(), findsNothing);
      expect(
        find.descendant(
          of: _action(MarkstreamActionKind.showMore),
          matching: find.byType(IosTextButton),
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Lucide.ImageDown), findsOneWidget);
      expect(find.byIcon(Lucide.Download), findsOneWidget);
      await tap(tester, find.byIcon(LucideIcons.moveHorizontal));
      await tester.drag(viewer, const Offset(0, -4000));
      await tester.pumpAndSettle();
      await tap(tester, _action(MarkstreamActionKind.showMore));
      // The viewer also accepts a double tap to toggle the zoom.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(tester.widget<Table>(table).children, hasLength(46));
      await tap(tester, find.byIcon(Lucide.X));
      expect(tester.widget<Table>(table).children, hasLength(40));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a late chunk width after rotation cannot undo a wrap toggle', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(760, 360);
      addTearDown(tester.view.reset);
      final lines = List.filled(1200, 'x' * 27).join('\n');
      await tester.pumpWidget(
        _markdownHarness('~~~text\n$lines\n~~~', width: 320),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final wrap = find.byIcon(Lucide.WrapText);
      await tap(tester, wrap);
      tester.view.physicalSize = const Size(360, 760);
      await tester.pumpAndSettle();
      final before = transform.value.getMaxScaleOnAxis();
      await tap(tester, wrap);
      expect(transform.value.getMaxScaleOnAxis(), closeTo(before, .001));
      await tap(tester, more);
      await tap(tester, find.byIcon(LucideIcons.moveHorizontal));
      expect(transform.value.getMaxScaleOnAxis(), lessThan(before));
    });

    testWidgets('wrapped code only reflows when the pinch settles', (
      tester,
    ) async {
      final lines = List.filled(320, 'x' * 100).join('\n');
      await tester.pumpWidget(
        _markdownHarness('~~~text\n$lines\n~~~', width: 320),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      await tap(tester, find.byIcon(Lucide.WrapText));
      final code = find.byType(MarkstreamCodeContent);
      final width = tester.getSize(code).width;
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final start = transform.value.getMaxScaleOnAxis();
      final center = tester.getCenter(viewer);
      final left = await tester.startGesture(center - const Offset(50, 0));
      final right = await tester.startGesture(center + const Offset(50, 0));
      for (var i = 0; i < 4; i++) {
        await left.moveBy(const Offset(-12, 0));
        await right.moveBy(const Offset(12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      final during = tester.getSize(code).width;
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(start));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(during, width);
      expect(
        tester.getSize(code).width * transform.value.getMaxScaleOnAxis(),
        closeTo(tester.getSize(viewer).width, .1),
      );
    });

    testWidgets('keeps very long code in a bounded lazy viewport when zoomed', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final lines = List.filled(1200, 'x' * 27).join('\n');
      await tester.pumpWidget(
        _markdownHarness('~~~text\n$lines\n~~~', width: 320),
      );
      await tester.pumpAndSettle();
      await tap(tester, open);
      final list = find.byKey(const ValueKey('markstream-virtualized-code'));
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final fit = transform.value.getMaxScaleOnAxis();
      expect(fit, inInclusiveRange(.8, .9));
      expect(
        tester.getSize(list).width * fit,
        closeTo(tester.getSize(viewer).width, .1),
      );
      await tap(tester, more);
      await tap(tester, find.byIcon(Lucide.Plus));
      await tap(tester, find.byIcon(LucideIcons.moveHorizontal));
      expect(transform.value.getMaxScaleOnAxis(), closeTo(fit, .001));
      await tap(tester, find.byIcon(Lucide.WrapText));
      expect(transform.value.getMaxScaleOnAxis(), closeTo(fit, .001));
      expect(
        tester.getSize(list).width * fit,
        closeTo(tester.getSize(viewer).width, .1),
      );
      expect(
        tester.getSize(list).height * fit,
        closeTo(tester.getSize(viewer).height, .1),
      );
      await tap(tester, find.byIcon(Lucide.WrapText));
      expect(transform.value.getMaxScaleOnAxis(), closeTo(fit, .001));
      await tester.drag(list, const Offset(0, -250));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'desktop code and tables have no mobile reader action',
      (tester) async {
        await tester.pumpWidget(
          _markdownHarness(
            '~~~dart\nfinal x = 1;\n~~~\n\n| A | B |\n| - | - |\n| a | b |',
          ),
        );
        await tester.pumpAndSettle();
        expect(open, findsNothing);
        expect(_action(MarkstreamActionKind.copyCode), findsOneWidget);
      },
      variant: const TargetPlatformVariant(<TargetPlatform>{
        TargetPlatform.macOS,
      }),
    );
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'mobile table appends full screen to the titled card on $platform',
      (tester) async {
        final previous = debugDefaultTargetPlatformOverride;
        debugDefaultTargetPlatformOverride = platform;
        try {
          await tester.pumpWidget(
            _markdownHarness(
              '| Name | Value |\n| - | - |\n| Alpha | 42 |',
              width: 320,
            ),
          );
          await tester.pumpAndSettle();
          final toolbar = find.byKey(
            const ValueKey('markdown-mobile-table-toolbar'),
          );
          expect(toolbar, findsOneWidget);
          expect(
            tester
                .widgetList<IosIconButton>(
                  find.descendant(
                    of: toolbar,
                    matching: find.byType(IosIconButton),
                  ),
                )
                .map((button) => button.icon),
            [Lucide.Copy, Lucide.ImageDown, Lucide.Download, Lucide.Maximize2],
          );
          expect(
            find.descendant(of: toolbar, matching: find.text('Table')),
            findsOneWidget,
          );
          final surface = tester.widget<Container>(
            find.byKey(const ValueKey('markstream-table-surface')),
          );
          expect(
            (surface.foregroundDecoration as BoxDecoration).borderRadius,
            BorderRadius.circular(12),
          );
          expect(
            tester.getBottomLeft(toolbar).dy,
            tester.getTopLeft(find.byType(Table)).dy,
          );
          expect(
            find.byKey(const ValueKey('markstream-table-hover-toolbar')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = previous;
        }
      },
    );
  }

  for (final width in [360.0, 700.0]) {
    testWidgets(
      'desktop table floats only five buttons without reserving space at $width',
      (tester) async {
        final previous = debugDefaultTargetPlatformOverride;
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          await tester.pumpWidget(
            _markdownHarness(
              '| A | B |\n| - | - |\n| alpha | beta |',
              width: width,
            ),
          );
          await tester.pumpAndSettle();
          final toolbar = find.byKey(
            const ValueKey('markstream-table-hover-toolbar'),
          );
          expect(
            find.byKey(const ValueKey('markdown-mobile-table-toolbar')),
            findsNothing,
          );
          expect(
            find.descendant(of: toolbar, matching: find.byType(IosIconButton)),
            findsNWidgets(5),
          );
          final bounds = tester.getRect(find.byType(Table));
          expect(
            bounds.top,
            closeTo(
              tester.getTopLeft(find.byType(MarkstreamTableBlock)).dy + 4,
              .1,
            ),
          );
          final blockBounds = tester.getRect(find.byType(MarkstreamTableBlock));
          expect(blockBounds.height, closeTo(bounds.height + 8, .01));
          expect(tester.widget<AnimatedOpacity>(toolbar).opacity, 0);
          final mouse = await tester.createGesture(
            kind: ui.PointerDeviceKind.mouse,
          );
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(bounds.center);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 80));
          final fade = find
              .descendant(of: toolbar, matching: find.byType(FadeTransition))
              .first;
          expect(
            tester.widget<FadeTransition>(fade).opacity.value,
            inExclusiveRange(0, 1),
          );
          await tester.pumpAndSettle();
          expect(tester.widget<AnimatedOpacity>(toolbar).opacity, 1);
          expect(tester.getRect(find.byType(Table)), bounds);
          expect(
            tester.getRect(find.byType(MarkstreamTableBlock)),
            blockBounds,
          );
          final buttons = tester.getRect(toolbar);
          expect(buttons.width, closeTo(5 * 28, .01));
          expect(buttons.height, closeTo(28, .01));
          expect(buttons.right, closeTo(bounds.right, .01));
          expect(buttons.overlaps(bounds), isFalse);
          await mouse.moveTo(tester.getCenter(toolbar));
          await tester.pumpAndSettle();
          expect(tester.widget<AnimatedOpacity>(toolbar).opacity, 1);
          await mouse.moveTo(Offset.zero);
          await tester.pumpAndSettle();
          expect(tester.widget<AnimatedOpacity>(toolbar).opacity, 0);
          expect(tester.getRect(find.byType(Table)), bounds);
          await mouse.removePointer();
        } finally {
          debugDefaultTargetPlatformOverride = previous;
        }
      },
    );
  }

  testWidgets(
    'code header space toggles independently of copy and full screen',
    (tester) async {
      final harness = await createBusinessTestHarness(
        initial: const {
          'display_auto_collapse_code_block_v1': true,
          'display_auto_collapse_code_block_lines_v1': 2,
        },
      );
      await tester.pumpWidget(
        _markdownHarness(
          '```dart\nchrome-one\nchrome-two\nchrome-three\n```',
          width: 360,
          businessPreferences: harness.preferences,
        ),
      );
      await tester.pumpAndSettle();
      final surface = find.byKey(const ValueKey('markstream-code-surface'));
      final container = tester.widget<Container>(surface);
      expect((container.decoration as BoxDecoration).border, isNull);
      expect(
        (container.foregroundDecoration as BoxDecoration).border!.top.width,
        1,
      );
      expect(
        (container.foregroundDecoration as BoxDecoration).borderRadius,
        BorderRadius.circular(16),
      );
      final fullScreen = tester.getRect(find.byTooltip('Full screen'));
      expect(fullScreen.right, closeTo(tester.getRect(surface).right - 12, .1));
      expect(
        tester.getRect(_action(MarkstreamActionKind.copyCode)).right,
        closeTo(fullScreen.left - 16, .1),
      );
      expect(
        tester.getRect(find.byTooltip('Save as file')).right,
        lessThanOrEqualTo(
          tester.getRect(_action(MarkstreamActionKind.copyCode)).left,
        ),
      );
      expect(_codeHeader(false), findsOneWidget);
      await tester.tap(_action(MarkstreamActionKind.copyCode));
      await tester.pumpAndSettle();
      expect(_codeHeader(false), findsOneWidget);
      final header = tester.getRect(_codeHeader(false));
      await tester.tapAt(Offset(header.right - 8, header.center.dy));
      await tester.pumpAndSettle();
      expect(_paragraphsWith('chrome-three', contains: true), hasLength(1));
      expect(
        find.byKey(const ValueKey('markstream-code-collapse-fade')),
        findsNothing,
      );
      await tester.tap(find.text('dart'));
      await tester.pumpAndSettle();
      expect(_paragraphsWith('chrome-three', contains: true), isEmpty);
      expect(
        find.byKey(const ValueKey('markstream-code-collapse-fade')),
        findsOneWidget,
      );
    },
  );

  testWidgets('MarkdownWithCodeHighlight renders mobile table export action', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | -: |
| Alpha | 42 |
''', width: 360),
      );
      await tester.pump();

      expect(find.text('Table'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('markdown-mobile-table-toolbar')),
        findsOneWidget,
      );
      expect(find.byTooltip('Copy Markdown'), findsOneWidget);
      expect(find.byTooltip('Export CSV'), findsOneWidget);
      expect(find.byTooltip('Save Image'), findsOneWidget);
      final tableBlock = find.byType(MarkstreamTableBlock);
      final richTextPlainText = tester
          .widgetList<RichText>(
            find.descendant(of: tableBlock, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText());
      final plainText = richTextPlainText.join('\n');
      expect(plainText, contains('Name'));
      expect(plainText, contains('42'));
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight expands compact tables for export', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _settingsHarness(
          onSettingsReady: (_) {},
          child: const SizedBox(
            width: 320,
            child: ExportCaptureScope(
              enabled: true,
              child: MarkdownWithCodeHighlight(
                text: '''
| One | Two | Three | Four | Five |
| - | - | - | - | - |
| Alpha | Beta | Gamma | Delta | Epsilon |
''',
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('markstream-table-scroll')),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight keeps table actions out of body', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | Beta |
''', width: 360),
      );
      await tester.pump();

      final body = find.byType(Table);
      expect(body, findsOneWidget);
      expect(
        find.descendant(of: body, matching: find.byTooltip('Export CSV')),
        findsNothing,
      );
      expect(
        find.descendant(of: body, matching: find.byTooltip('Copy Markdown')),
        findsNothing,
      );
      expect(
        find.descendant(of: body, matching: find.byTooltip('Export as Image')),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight copies markdown table syntax', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      String? clipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final data = Map<String, dynamic>.from(call.arguments as Map);
              clipboardText = data['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | Beta |
''', width: 360),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Copy Markdown'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));

      expect(
        clipboardText,
        '| Name | Value |\n'
        '| --- | --- |\n'
        '| Alpha | Beta |',
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight centers padded table cells', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _markdownHarness('''
| 项目 | 状态 |
| :---: | :---: |
| 单字 |   中   |
''', width: 360),
      );
      await tester.pump();

      final body = find.byType(Table);
      expect(body, findsOneWidget);
      final cell = tester.widget<Table>(body).children[1].children[1];
      final expectedSecondColumnCenter = tester
          .getCenter(find.byWidget(cell))
          .dx;
      final centeredCellText = find.descendant(
        of: body,
        matching: find.byWidgetPredicate(
          (widget) => widget is RichText && widget.text.toPlainText() == '中',
          description: 'centered table cell text',
        ),
      );
      expect(centeredCellText, findsOneWidget);

      expect(
        (tester.getCenter(centeredCellText).dx - expectedSecondColumnCenter)
            .abs(),
        lessThan(1.0),
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight does not scroll narrow table', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | Beta |
''', width: 360),
      );
      await tester.pump();

      final tableBlock = find.byType(MarkstreamTableBlock);
      expect(tableBlock, findsOneWidget);
      final table = tester.widget<Table>(find.byType(Table));
      expect(table.border?.horizontalInside.width, greaterThan(0));
      expect(table.border?.verticalInside.width, greaterThan(0));
      final surface = tester.widget<Container>(
        find.byKey(const ValueKey('markstream-table-surface')),
      );
      expect(
        (surface.foregroundDecoration as BoxDecoration).border!.top.width,
        MarkstreamTheme.stroke,
      );
      expect(surface.clipBehavior, Clip.antiAlias);
      expect(
        find.descendant(
          of: tableBlock,
          matching: find.byKey(const ValueKey('markstream-table-scroll')),
        ),
        findsNothing,
      );
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets(
    'MarkdownWithCodeHighlight does not scroll three-column narrow table',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      try {
        _overrideMarkdownTablePlatform(TargetPlatform.android);
        await tester.pumpWidget(
          _markdownHarness('''
| Name | Value | Note |
| - | - | - |
| A | B | C |
''', width: 320),
        );
        await tester.pump();

        final tableBlock = find.byType(MarkstreamTableBlock);
        expect(tableBlock, findsOneWidget);
        expect(
          find.descendant(
            of: tableBlock,
            matching: find.byKey(const ValueKey('markstream-table-scroll')),
          ),
          findsNothing,
        );
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight saves table image on image action tap',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      try {
        _overrideMarkdownTablePlatform(TargetPlatform.android);
        var savedToGallery = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('image_gallery_saver_plus'),
              (call) async {
                if (call.method == 'saveImageToGallery') {
                  savedToGallery = true;
                  return <String, Object>{'isSuccess': true};
                }
                return null;
              },
            );
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                const MethodChannel('image_gallery_saver_plus'),
                null,
              );
        });

        await tester.pumpWidget(
          _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | 42 |
''', width: 360),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('Save Image'));
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pump(const Duration(seconds: 4));

        expect(savedToGallery, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets('MarkdownWithCodeHighlight saves an opaque table image', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      Uint8List? savedBytes;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('image_gallery_saver_plus'),
            (call) async {
              if (call.method == 'saveImageToGallery') {
                final raw = call.arguments['imageBytes'];
                if (raw is Uint8List) {
                  savedBytes = raw;
                } else if (raw is List<int>) {
                  savedBytes = Uint8List.fromList(raw);
                }
                return <String, Object>{'isSuccess': true};
              }
              return null;
            },
          );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel('image_gallery_saver_plus'),
              null,
            );
      });

      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | 42 |
''', width: 360),
      );
      await tester.pump();

      await tester.tap(find.byTooltip('Save Image'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump(const Duration(seconds: 4));

      expect(savedBytes, isNotNull);
      await tester.runAsync(() async {
        final pixels = await _pngRgbaPixels(savedBytes!);
        expect(pixels, isNotEmpty);
        for (var i = 3; i < pixels.length; i += 4) {
          expect(pixels[i], 255);
        }
      });
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('paragraph selection keeps line breaks through streaming', (
    tester,
  ) async {
    const text = 'First paragraph.\n\nSecond paragraph.';
    final streaming = ValueNotifier(true);
    addTearDown(streaming.dispose);
    String? selected;
    await tester.pumpWidget(
      _settingsHarness(
        onSettingsReady: (_) {},
        child: SelectionArea(
          onSelectionChanged: (content) => selected = content?.plainText,
          child: Align(
            alignment: Alignment.topLeft,
            child: ValueListenableBuilder<bool>(
              valueListenable: streaming,
              builder: (_, value, _) =>
                  MarkdownWithCodeHighlight(text: text, streaming: value),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final value in [true, false]) {
      streaming.value = value;
      await tester.pumpAndSettle();
      final region = tester.state<SelectableRegionState>(
        find.byType(SelectableRegion),
      );
      region.selectAll(SelectionChangedCause.keyboard);
      await tester.pumpAndSettle();
      expect(selected, text, reason: 'streaming=$value');
      region.clearSelection();
      await tester.pump();

      // A drag across the gap must include the same break as Select All.
      final first = _paragraphContaining('First paragraph.');
      final second = _paragraphContaining('Second paragraph.');
      final start = first.localToGlobal(const Offset(1, 8));
      final end = second.localToGlobal(Offset(second.size.width - 1, 8));
      for (final reverse in [true, false]) {
        // Separate the gestures so reversing at the previous endpoint does
        // not become a double click and select a word instead of a range.
        await tester.pump(const Duration(milliseconds: 400));
        final gesture = await tester.startGesture(
          reverse ? end : start,
          kind: ui.PointerDeviceKind.mouse,
        );
        await tester.pump();
        await gesture.moveTo(reverse ? start : end);
        await tester.pump();
        await gesture.up();
        await gesture.removePointer();
        await tester.pumpAndSettle();
        expect(selected, text, reason: 'streaming=$value reverse=$reverse');
        region.clearSelection();
        await tester.pump();
      }
    }
  }, variant: TargetPlatformVariant.desktop());

  for (final longReply in [false, true]) {
    testWidgets(
      'streaming table preserves its offset and active drag (long=$longReply)',
      (tester) async {
        final previousPlatform = debugDefaultTargetPlatformOverride;
        try {
          _overrideMarkdownTablePlatform(TargetPlatform.iOS);
          await tester.binding.setSurfaceSize(const Size(800, 1600));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final prefix = longReply ? '${'Intro text. ' * 50}\n\n' : '';
          final text = ValueNotifier('$prefix$_wideTableHeader| apple');
          addTearDown(text.dispose);
          await tester.pumpWidget(_streamingMarkdownHarness(text, width: 320));
          await tester.pump();
          final viewport = find.byKey(
            const ValueKey('markstream-table-scroll'),
          );
          final scroll = find.descendant(
            of: viewport,
            matching: find.byType(Scrollable),
          );
          final state = tester.state<ScrollableState>(scroll);
          await tester.drag(viewport, const Offset(-100, 0));
          await tester.pumpAndSettle();
          final offset = state.position.pixels;
          expect(offset, greaterThan(50));

          text.value += ' banana';
          await tester.pump();
          expect(tester.state<ScrollableState>(scroll), same(state));
          expect(state.position.pixels, offset);
          expect(_paragraphsWith('apple banana', contains: true), isNotEmpty);

          final gesture = await tester.startGesture(tester.getCenter(viewport));
          await gesture.moveBy(const Offset(-40, 0));
          await tester.pump();
          final duringDrag = state.position.pixels;
          text.value += ' cherry';
          await tester.pump();
          expect(tester.state<ScrollableState>(scroll), same(state));
          expect(state.position.pixels, duringDrag);
          await gesture.moveBy(const Offset(-40, 0));
          await tester.pump();
          expect(state.position.pixels, greaterThan(duringDrag));
          await gesture.up();
          await tester.pumpAndSettle();
        } finally {
          debugDefaultTargetPlatformOverride = previousPlatform;
        }
      },
    );
  }

  testWidgets(
    'table offset survives stream growth, block close and completion',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      try {
        _overrideMarkdownTablePlatform(TargetPlatform.iOS);
        var text = '$_wideTableHeader| apple';
        Future<void> render({bool streaming = true}) async {
          await tester.pumpWidget(
            _markdownHarness(text, width: 320, streaming: streaming),
          );
          await tester.pump();
        }

        await render();
        final viewport = find.byKey(const ValueKey('markstream-table-scroll'));
        final scroll = find.descendant(
          of: viewport,
          matching: find.byType(Scrollable),
        );
        final state = tester.state<ScrollableState>(scroll);
        await tester.drag(viewport, const Offset(-100, 0));
        await tester.pumpAndSettle();
        final offset = state.position.pixels;
        expect(offset, greaterThan(50));

        // Cross the old whole-document / incremental rendering threshold.
        text += ' | ${'wide ' * 100} | C | D | E |';
        expect(text.length, greaterThan(512));
        await render();
        expect(tester.state<ScrollableState>(scroll), same(state));
        expect(state.position.pixels, offset);
        for (final suffix in ['\n', '\nFollowing paragraph']) {
          text += suffix;
          await render();
          expect(tester.state<ScrollableState>(scroll), same(state));
          expect(state.position.pixels, offset);
        }
        await render(streaming: false);
        expect(tester.state<ScrollableState>(scroll), same(state));
        expect(state.position.pixels, offset);
        expect(
          _paragraphsWith('Following paragraph', contains: true),
          isNotEmpty,
        );

        text = text.replaceFirst('apple', 'replacement');
        await render(streaming: false);
        expect(tester.state<ScrollableState>(scroll).position.pixels, 0);
        expect(_paragraphsWith('replacement', contains: true), isNotEmpty);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets('appending to a table reuses the earlier table and its offset', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.iOS);
      final text = ValueNotifier(
        '$_wideTableHeader| apple | B | C | D | E |\n\n$_wideTableHeader| banana',
      );
      addTearDown(text.dispose);
      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 320));
      await tester.pump();
      final viewports = find.byKey(const ValueKey('markstream-table-scroll'));
      expect(viewports, findsNWidgets(2));
      final states = <ScrollableState>[];
      for (var i = 0; i < 2; i++) {
        states.add(
          tester.state<ScrollableState>(
            find.descendant(
              of: viewports.at(i),
              matching: find.byType(Scrollable),
            ),
          ),
        );
        await tester.drag(viewports.at(i), Offset(-80.0 * (i + 1), 0));
        await tester.pumpAndSettle();
      }
      final offsets = states.map((state) => state.position.pixels).toList();
      expect(offsets.first, greaterThan(0));
      expect(offsets.last, greaterThan(offsets.first));
      final cached = tester
          .widget<MarkstreamTableBlock>(find.byType(MarkstreamTableBlock).first)
          .node;

      text.value += ' cherry';
      await tester.pump();
      expect(
        tester
            .widget<MarkstreamTableBlock>(
              find.byType(MarkstreamTableBlock).first,
            )
            .node,
        same(cached),
      );
      for (var i = 0; i < 2; i++) {
        final state = tester.state<ScrollableState>(
          find.descendant(
            of: viewports.at(i),
            matching: find.byType(Scrollable),
          ),
        );
        expect(state, same(states[i]));
        expect(state.position.pixels, offsets[i]);
      }
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets('MarkdownWithCodeHighlight scrolls only overflowing table', (
    tester,
  ) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    try {
      _overrideMarkdownTablePlatform(TargetPlatform.android);
      await tester.pumpWidget(
        _markdownHarness('''
| Very long header | Another very long header | Third very long header | Fourth very long header |
| - | - | - | - |
| A very long value that should wrap inside the cell | Second long value | Third long value | Fourth long value |
''', width: 320),
      );
      await tester.pump();

      final tableBlock = find.byType(MarkstreamTableBlock);
      expect(tableBlock, findsOneWidget);
      expect(tester.getSize(tableBlock).width, lessThanOrEqualTo(320));
      expect(
        find.descendant(
          of: tableBlock,
          matching: find.byKey(const ValueKey('markstream-table-scroll')),
        ),
        findsOneWidget,
      );
      final scrollView = tester.widget<SingleChildScrollView>(
        find.descendant(
          of: tableBlock,
          matching: find.byKey(const ValueKey('markstream-table-scroll')),
        ),
      );
      expect(scrollView.physics, isA<ClampingScrollPhysics>());
    } finally {
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  });

  testWidgets(
    'MarkdownWithCodeHighlight does not add a bottom fade while streaming',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          'This answer is still arriving without a message-local fade mask.',
          streaming: true,
        ),
      );
      await tester.pump();

      expect(
        find.byKey(const ValueKey('streaming-markdown-tail-fade')),
        findsNothing,
      );
    },
  );

  testWidgets('MarkdownWithCodeHighlight debounces long streaming reparses', (
    tester,
  ) async {
    final baseLines = List<String>.filled(
      260,
      'streaming markdown keeps a rich rendered frame',
    ).join('\n');
    final text = ValueNotifier<String>('$baseLines\nold-tail');

    await tester.pumpWidget(_streamingMarkdownHarness(text));
    await tester.pump();

    expect(_paragraphsWith('old-tail', contains: true), hasLength(1));

    text.value = '$baseLines\nold-tail new-tail';
    await tester.pump(const Duration(milliseconds: 20));

    expect(_paragraphsWith('old-tail', contains: true), hasLength(1));
    expect(_paragraphsWith('new-tail', contains: true), isEmpty);

    await tester.pump(const Duration(milliseconds: 180));

    expect(_paragraphsWith('new-tail', contains: true), hasLength(1));
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps refreshing during continuous long streams',
    (tester) async {
      final baseLines = List<String>.filled(
        260,
        'continuous streaming markdown keeps rendered frames moving',
      ).join('\n');
      final text = ValueNotifier<String>('$baseLines\nframe-0');

      await tester.pumpWidget(_streamingMarkdownHarness(text));
      await tester.pump();

      text.value = '$baseLines\nframe-1';
      await tester.pump(const Duration(milliseconds: 50));
      text.value = '$baseLines\nframe-2';
      await tester.pump(const Duration(milliseconds: 50));
      text.value = '$baseLines\nframe-3';
      await tester.pump(const Duration(milliseconds: 50));
      // The throttle publishes the text the last build saw, so the newest value
      // lands one window later. Give it that window rather than pinning the
      // test to the exact interval.
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump(const Duration(milliseconds: 60));

      expect(_paragraphsWith('frame-3', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight caps rendered rows for streaming long tables',
    (tester) async {
      final rows = List<String>.generate(40, (i) => '| row$i | value$i |');
      await tester.pumpWidget(
        _markdownHarness(
          '''
| Name | Value |
| - | - |
${rows.join('\n')}
''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final body = find.byType(Table);
      final plainText = tester
          .widgetList<RichText>(
            find.descendant(of: body, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText())
          .join('\n');

      expect(plainText, contains('row0'));
      expect(
        tester.widget<Table>(body).children,
        hasLength(PerformanceLimits.streamingTableRows),
      );
      expect(plainText, contains('row28'));
      expect(plainText, isNot(contains('row29')));
      expect(plainText, isNot(contains('row39')));
    },
  );

  testWidgets('D5 completed table builds bounded row pages', (tester) async {
    final rows = List<String>.generate(
      1000,
      (index) => '| row$index | value$index |',
    );
    await tester.pumpWidget(
      _markdownHarness('''
| Name | Value |
| - | - |
${rows.join('\n')}
''', width: 360),
    );
    await tester.pump();

    String renderedTableText() => tester
        .widgetList<RichText>(
          find.descendant(
            of: find.byType(Table),
            matching: find.byType(RichText),
          ),
        )
        .map((widget) => widget.text.toPlainText())
        .join('\n');

    expect(renderedTableText(), contains('row0'));
    expect(renderedTableText(), isNot(contains('row999')));
    expect(_action(MarkstreamActionKind.showMore), findsOneWidget);

    tester
        .widget<MarkstreamActionButton>(_action(MarkstreamActionKind.showMore))
        .action
        .onInvoke();
    await tester.pump();

    expect(renderedTableText(), contains('row100'));
    expect(renderedTableText(), isNot(contains('row999')));
  });

  testWidgets('D5 completed code uses a lazy chunk viewport', (tester) async {
    final code = List<String>.generate(
      10000,
      (index) => 'line$index',
    ).join('\n');
    await tester.pumpWidget(
      _markdownHarness('```text\n$code\n```', width: 500),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('markstream-virtualized-code')),
      findsOneWidget,
    );
    expect(find.byType(MarkstreamCodeContent), findsWidgets);
    expect(find.byType(MarkstreamCodeContent).evaluate().length, lessThan(10));
    expect(_paragraphsWith('line9999', contains: true), isEmpty);
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps an unfinished streaming table row in table layout',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '''
| 水果 | 颜色 | 价格 |
| - | - | - |
| 苹果 | 红色 | ¥9.9 |
| 葡萄 🍇 | 紫色 | ¥12.8
''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final body = find.byType(Table);
      expect(body, findsOneWidget);
      final tableText = tester
          .widgetList<RichText>(
            find.descendant(of: body, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText())
          .join('\n');
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(tableText, contains('葡萄 🍇'));
      expect(tableText, contains('¥12.8'));
      expect(allText, isNot(contains('| 葡萄 🍇 | 紫色 | ¥12.8')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps a just-started streaming table row in table layout',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '''
| 水果 | 颜色 | 价格 |
| - | - | - |
| 葡萄 🍇''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final body = find.byType(Table);
      expect(body, findsOneWidget);
      final tableText = tester
          .widgetList<RichText>(
            find.descendant(of: body, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText())
          .join('\n');
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(tableText, contains('葡萄 🍇'));
      expect(allText, isNot(contains('| 葡萄 🍇')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps a streaming table stable while a row grows',
    (tester) async {
      const prefix = '''
| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |
| 代码 | `code` | 表格内行内代码 |
| 加粗 | **重要** | 表格内加粗文字 |
| 混合 | `代码` 和 **加粗** | 表格内混合样式 |

| 测试类别 | 项目数 | 状态 |
| :------- | :----: | :--: |
| 标题层级 |   6    |  ⬜  |''';
      final text = ValueNotifier<String>('$prefix\n| 文本样式 |');
      addTearDown(text.dispose);

      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      await tester.pump();
      text.value = '$prefix\n| 文本样式 |   7';
      await tester.pump();

      final bodies = find.byType(Table);
      expect(bodies, findsNWidgets(2));
      final secondBody = bodies.last;
      final tableText = tester
          .widgetList<RichText>(
            find.descendant(of: secondBody, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText())
          .join('\n');
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(tableText, contains('文本样式'));
      expect(tableText, contains('7'));
      expect(allText, isNot(contains('| 文本样式 |   7')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps a bare streaming table row pipe in table layout',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '''
| 测试类别 | 项目数 | 状态 |
| :------- | :----: | :--: |
| 标题层级 |   6    |  ⬜  |
|''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final body = find.byType(Table);
      expect(body, findsOneWidget);
      final tableText = tester
          .widgetList<RichText>(
            find.descendant(of: body, matching: find.byType(RichText)),
          )
          .map((widget) => widget.text.toPlainText())
          .join('\n');
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(tableText, isNot(contains('|')));
      expect(allText.replaceAll(tableText, ''), isNot(contains('|')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps a following streaming table header in table layout',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '''
| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |

| 测试类别 | 项目数 | 状态 |''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final bodies = find.byType(Table);
      expect(bodies, findsNWidgets(2));
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(allText, isNot(contains('| 测试类别 | 项目数 | 状态 |')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps a following streaming table partial divider in table layout',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '''
| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |

| 测试类别 | 项目数 | 状态 |
| :------- | :----''',
          width: 360,
          streaming: true,
        ),
      );
      await tester.pump();

      final bodies = find.byType(Table);
      expect(bodies, findsNWidgets(2));
      final allText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');

      expect(allText, isNot(contains('| 测试类别 | 项目数 | 状态 |')));
      expect(allText, isNot(contains('| :------- | :----')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps streaming table starts out of plain markdown text',
    (tester) async {
      const firstTable = '''
| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |
| 代码 | `code` | 表格内行内代码 |
| 加粗 | **重要** | 表格内加粗文字 |
| 混合 | `代码` 和 **加粗** | 表格内混合样式 |''';
      final text = ValueNotifier<String>('|');
      addTearDown(text.dispose);

      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      for (final frame in <String>[
        '| 类型',
        '| 类型 |',
        '| 类型 | 示例',
        '| 类型 | 示例 |',
        firstTable,
        '$firstTable\n\n|',
        '$firstTable\n\n| 测试类别',
        '$firstTable\n\n| 测试类别 |',
        '$firstTable\n\n| 测试类别 | 项目数',
        '$firstTable\n\n| 测试类别 | 项目数 |',
        '$firstTable\n\n| 测试类别 | 项目数 | 状态',
        '$firstTable\n\n| 测试类别 | 项目数 | 状态 |',
      ]) {
        text.value = frame;
        await tester.pump();

        final tableNodes = tester.widgetList<MarkstreamTableBlock>(
          find.byType(MarkstreamTableBlock),
        );
        expect(tableNodes, isNotEmpty, reason: frame);
        final allText = tableNodes
            .map((widget) => toPlainText(widget.node))
            .join('\n');

        expect(
          allText,
          isNot(contains('|')),
          reason: 'streaming frame should not expose markdown pipes: $frame',
        );
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps rich table rows stable while inline markdown grows',
    (tester) async {
      const prefix = '''
### 4. 表格中的特殊内容

| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |
| 代码 | `code` | 表格内行内代码 |
| 加粗 | **重要** | 表格内加粗文字 |''';
      final text = ValueNotifier<String>('$prefix\n| 混合 |');
      addTearDown(text.dispose);

      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      for (final frame in <String>[
        '$prefix\n| 混合 | `',
        '$prefix\n| 混合 | `代码',
        '$prefix\n| 混合 | `代码`',
        '$prefix\n| 混合 | `代码` 和 **',
        '$prefix\n| 混合 | `代码` 和 **加粗',
        '$prefix\n| 混合 | `代码` 和 **加粗**',
        '$prefix\n| 混合 | `代码` 和 **加粗** |',
        '$prefix\n| 混合 | `代码` 和 **加粗** | 表格内混合样式',
      ]) {
        text.value = frame;
        await tester.pump();

        final body = find.byType(Table);
        expect(body, findsOneWidget, reason: frame);
        final allText = markdownParagraphs(
          tester,
        ).map((widget) => widget.text.toPlainText()).join('\n');

        expect(
          allText,
          isNot(contains('| 混合')),
          reason: 'rich table row should not leak markdown pipes: $frame',
        );
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders light default blockquote line as gray',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '> 引用内容\n> 第二行',
          width: 320,
          theme: buildLightThemeForScheme(ThemePalettes.defaultPalette.light),
        ),
      );
      await tester.pump();

      final blockquote = find.byKey(const ValueKey('markstream-quote'));
      expect(blockquote, findsOneWidget);

      final painter = tester.widget<CustomPaint>(blockquote).painter!;
      final cs = Theme.of(tester.element(blockquote)).colorScheme;
      expect(
        (Canvas canvas) => painter.paint(canvas, tester.getSize(blockquote)),
        paints..rrect(
          color: cs.onSurface.withValues(alpha: .14),
          rrect: RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, 3, tester.getSize(blockquote).height),
            const Radius.circular(1.5),
          ),
        ),
      );
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps dark default blockquote line gray',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          '> 引用内容\n> 第二行',
          width: 320,
          theme: buildLightThemeForScheme(ThemePalettes.defaultPalette.light),
          darkTheme: buildDarkThemeForScheme(ThemePalettes.defaultPalette.dark),
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pump();

      final blockquote = find.byKey(const ValueKey('markstream-quote'));
      expect(blockquote, findsOneWidget);

      final painter = tester.widget<CustomPaint>(blockquote).painter!;
      expect(
        (Canvas canvas) => painter.paint(canvas, tester.getSize(blockquote)),
        paints..rrect(color: Colors.white.withValues(alpha: .20)),
      );
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps late document tables stable after code blocks',
    (tester) async {
      const prefix = r'''
# Markdown 渲染能力测试文档

## 七、代码与语法高亮

```python
def fibonacci(n):
    return n
```

```javascript
const greet = (name) => {
  return `Hello, ${name}!`;
};
```

```html
<div class="container">
  <p>这是一个段落。</p>
</div>
```

```json
{
  "features": ["headings", "lists", "tables", "code"]
}
```

## 十、复杂混合布局

### 3. 引用中的代码

> 在引用中插入代码：
>
> ```bash
> echo "Hello from inside a blockquote!"
> ```

### 4. 表格中的特殊内容

| 类型 | 示例 | 说明 |
| :--- | :--- | :--- |
| 链接 | [点击](https://example.com) | 表格内链接 |
| 代码 | `code` | 表格内行内代码 |
| 加粗 | **重要** | 表格内加粗文字 |''';
      final text = ValueNotifier<String>('$prefix\n| 混合 |');
      addTearDown(text.dispose);

      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      for (final frame in <String>[
        '$prefix\n| 混合 | `代码` 和 **加粗** |',
        '$prefix\n| 混合 | `代码` 和 **加粗** | 表格内混合样式',
        '$prefix\n| 混合 | `代码` 和 **加粗** | 表格内混合样式 |',
        '$prefix\n| 混合 | `代码` 和 **加粗** | 表格内混合样式 |\n\n## 总结\n\n| 测试类别',
        '$prefix\n| 混合 | `代码` 和 **加粗** | 表格内混合样式 |\n\n## 总结\n\n| 测试类别 | 项目数 | 状态 |\n| :------- | :----: | :--: |\n| 特殊符号 |   4',
      ]) {
        text.value = frame;
        await tester.pump();

        final allText = markdownParagraphs(
          tester,
        ).map((widget) => widget.text.toPlainText()).join('\n');
        final codeText = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(MarkstreamCodeContent),
                matching: _codeTextFinder(),
              ),
            )
            .map((widget) => widget.textSpan?.toPlainText() ?? widget.data)
            .join('\n');
        final blockquote = find.byKey(const ValueKey('markstream-quote'));
        final blockquoteCodeText = tester
            .widgetList<Text>(
              find.descendant(of: blockquote, matching: _codeTextFinder()),
            )
            .map((widget) => widget.textSpan?.toPlainText() ?? widget.data)
            .join('\n');

        expect(allText, isNot(contains('| 混合')), reason: frame);
        expect(allText, isNot(contains('| 测试类别')), reason: frame);
        expect(allText, isNot(contains('| 特殊符号')), reason: frame);
        expect(
          find.descendant(
            of: blockquote,
            matching: find.byType(MarkstreamCodeContent),
          ),
          findsOneWidget,
          reason: frame,
        );
        expect(
          blockquoteCodeText,
          contains('echo "Hello from inside a blockquote!"'),
        );
        expect(blockquoteCodeText, isNot(contains('表格中的特殊内容')), reason: frame);
        expect(codeText, isNot(contains('表格中的特殊内容')), reason: frame);
        expect(codeText, isNot(contains('## 总结')), reason: frame);
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps quoted fences literal inside normal code blocks',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
```markdown
> ```bash
> echo "inside example"
> ```
```
'''),
      );
      await tester.pump();

      final codeText = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(MarkstreamCodeContent),
              matching: _codeTextFinder(),
            ),
          )
          .map((widget) => widget.textSpan?.toPlainText() ?? widget.data)
          .join('\n');

      expect(codeText, contains('> ```bash'));
      expect(codeText, contains('> ```'));
      expect(codeText, isNot(contains('\uE000')));
      expect(codeText, isNot(contains('\uE001')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps list-started code fences protected',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
- ```dart
  final value = "$foo$";
  ```
'''),
      );
      await tester.pump();

      final codeText = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(MarkstreamCodeContent),
              matching: _codeTextFinder(),
            ),
          )
          .map((widget) => widget.textSpan?.toPlainText() ?? widget.data)
          .join('\n');

      expect(_findMathWidget(), findsNothing);
      expect(codeText, contains(r'final value = "$foo$";'));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows cached Mermaid bitmap while streaming',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      const code = 'graph TD\nA-->B';
      MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
$code
''', streaming: true),
      );
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(_paragraphsWith('graph TD', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight frames cached Mermaid image in preview shell',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      const code = 'graph TD\nA-->B';
      MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
$code
```'''),
      );
      await tester.pump();

      expect(_paragraphsWith('Image', contains: false), hasLength(1));
      expect(_paragraphsWith('Code', contains: false), hasLength(1));
      expect(_paragraphsWith('Copy', contains: false), isEmpty);
      expect(_paragraphsWith('Export PNG', contains: false), isEmpty);
      expect(_paragraphsWith('Full screen', contains: false), isEmpty);
      expect(find.byTooltip('Copy'), findsOneWidget);
      expect(find.byTooltip('Export PNG'), findsOneWidget);
      expect(find.byTooltip('Full screen'), findsOneWidget);
      expect(
        tester
            .getSize(find.byKey(const ValueKey('mermaid-preview-body')))
            .height,
        406,
      );
      expect(find.byType(Image), findsOneWidget);
      expect(_paragraphsWith('graph TD', contains: true), isEmpty);
    },
  );

  testWidgets('MarkdownWithCodeHighlight disables selection for Mermaid tabs', (
    tester,
  ) async {
    addTearDown(MermaidImageCache.clear);
    const code = 'graph TD\nA-->B';
    MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

    await tester.pumpWidget(
      _markdownHarness('''
```mermaid
$code
```'''),
    );
    await tester.pump();

    for (final label in ['Image', 'Code']) {
      final selectionContainers = find.ancestor(
        of: find.text(label),
        matching: find.byType(SelectionContainer),
      );

      expect(
        tester
            .widgetList<SelectionContainer>(selectionContainers)
            .any((widget) => widget.delegate == null),
        isTrue,
      );
    }
  });

  testWidgets(
    'MarkdownWithCodeHighlight opens Mermaid image from preview tap',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      const code = 'graph TD\nA-->B';
      MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
$code
```'''),
      );
      await tester.pump();

      await tester.tap(find.byType(Image));
      await tester.pumpAndSettle();

      expect(find.byType(ImageViewerPage), findsOneWidget);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight pins Mermaid actions to trailing edge on wide layouts',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      const code = 'graph TD\nA-->B';
      MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
$code
```''', width: 800),
      );
      await tester.pump();

      final bodyRight = tester
          .getTopRight(find.byKey(const ValueKey('mermaid-preview-body')))
          .dx;
      final fullScreenRight = tester
          .getTopRight(find.byTooltip('Full screen'))
          .dx;

      expect(bodyRight - fullScreenRight, lessThanOrEqualTo(14));
    },
  );

  testWidgets('MarkdownWithCodeHighlight toggles Mermaid image and code tabs', (
    tester,
  ) async {
    addTearDown(MermaidImageCache.clear);
    const code = 'graph TD\nA-->B';
    MermaidImageCache.put(code, Uint8List.fromList(_transparentPngBytes));

    await tester.pumpWidget(
      _markdownHarness('''
```mermaid
$code
```'''),
    );
    await tester.pump();

    await tester.tap(find.text('Code'));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsNothing);
    expect(_paragraphsWith('graph TD', contains: true), hasLength(1));

    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(_paragraphsWith('graph TD', contains: true), isEmpty);
  });

  testWidgets('Mermaid keeps theme ink instead of inherited text color', (
    tester,
  ) async {
    addTearDown(MermaidImageCache.clear);
    addTearDown(() => debugMermaidBitmapRenderOverride = null);
    MermaidImageCache.clear();

    const inheritedInk = Color(0xFFCC3300);
    const themeInk = Color(0xFF112233);
    Map<String, String>? capturedThemeVars;
    debugMermaidBitmapRenderOverride = (code, isDark, themeVars) async {
      capturedThemeVars = Map<String, String>.from(themeVars);
      return MermaidBitmapRenderResult.failed();
    };

    final baseTheme = ThemeData.light();
    final theme = baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(onSurface: themeInk),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => SettingsProvider(createBusinessTestPreferences()),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: theme,
          home: Scaffold(
            body: DefaultTextStyle.merge(
              style: const TextStyle(color: inheritedInk),
              child: const MarkdownWithCodeHighlight(
                text: '```mermaid\ngraph TD\nA-->B\n```',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 240));

    expect(capturedThemeVars, isNotNull);
    for (final key in const [
      'lineColor',
      'textColor',
      'actorTextColor',
      'taskTextDarkColor',
      'labelColor',
    ]) {
      expect(capturedThemeVars![key], '#112233', reason: key);
    }
  });

  testWidgets(
    'MarkdownWithCodeHighlight shows fixed Mermaid loading state while rendering',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      addTearDown(() => debugMermaidBitmapRenderOverride = null);
      final render = Completer<MermaidBitmapRenderResult>();
      debugMermaidBitmapRenderOverride = (code, isDark, themeVars) {
        return render.future;
      };

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
graph TD
A-->B
```'''),
      );
      await tester.pump(const Duration(milliseconds: 240));

      expect(
        tester
            .getSize(find.byKey(const ValueKey('mermaid-preview-body')))
            .height,
        406,
      );
      expect(
        _paragraphsWith('Generating image', contains: false),
        hasLength(1),
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byType(Image), findsNothing);
      expect(_paragraphsWith('graph TD', contains: true), isEmpty);
      render.complete(MermaidBitmapRenderResult.failed());
      await tester.pump();
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows Mermaid error preview after render failure',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      addTearDown(() => debugMermaidBitmapRenderOverride = null);
      debugMermaidBitmapRenderOverride = (code, isDark, themeVars) async {
        return MermaidBitmapRenderResult.failed();
      };

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
graph TD
A-->
```'''),
      );
      await tester.pump(const Duration(milliseconds: 240));
      await tester.pump();

      expect(
        _paragraphsWith(
          'Generation failed. Try asking another way.',
          contains: false,
        ),
        hasLength(1),
      );
      expect(find.byType(Image), findsNothing);
      expect(_paragraphsWith('graph TD', contains: true), isEmpty);

      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();

      expect(_paragraphsWith('graph TD', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps Mermaid bitmap visible while streaming code grows',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      const firstCode = 'graph TD\nA-->B';
      MermaidImageCache.put(
        firstCode,
        Uint8List.fromList(_transparentPngBytes),
      );
      final text = ValueNotifier<String>('''
```mermaid
$firstCode
''');

      await tester.pumpWidget(_streamingMarkdownHarness(text));
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);

      text.value =
          '''
```mermaid
$firstCode
B-->C
''';
      await tester.pump();

      expect(find.byType(Image), findsOneWidget);
      expect(_paragraphsWith('graph TD', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps previous Mermaid bitmap visible until streaming render succeeds',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      addTearDown(() => debugMermaidBitmapRenderOverride = null);
      const firstCode = 'graph TD\nA-->B';
      MermaidImageCache.put(
        firstCode,
        Uint8List.fromList(_transparentPngBytes),
      );
      final renderStarted = Completer<void>();
      final renderCanFinish = Completer<void>();
      debugMermaidBitmapRenderOverride = (code, isDark, themeVars) async {
        if (!renderStarted.isCompleted) renderStarted.complete();
        await renderCanFinish.future;
        return MermaidBitmapRenderResult.success(
          Uint8List.fromList(_secondPngBytes),
        );
      };
      final text = ValueNotifier<String>('''
```mermaid
$firstCode
''');

      await tester.pumpWidget(_streamingMarkdownHarness(text));
      await tester.pump();
      expect(_displayedImageBytes(tester), _transparentPngBytes);

      text.value =
          '''
```mermaid
$firstCode
B-->C
''';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await renderStarted.future;

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(_displayedImageBytes(tester), _transparentPngBytes);

      renderCanFinish.complete();
      await tester.pump();
      await tester.pump();

      expect(_displayedImageBytes(tester), _secondPngBytes);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps previous Mermaid bitmap when streaming render fails',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      addTearDown(() => debugMermaidBitmapRenderOverride = null);
      const firstCode = 'graph TD\nA-->B';
      MermaidImageCache.put(
        firstCode,
        Uint8List.fromList(_transparentPngBytes),
      );
      debugMermaidBitmapRenderOverride = (code, isDark, themeVars) async {
        return MermaidBitmapRenderResult.failed();
      };
      final text = ValueNotifier<String>('''
```mermaid
$firstCode
''');

      await tester.pumpWidget(_streamingMarkdownHarness(text));
      await tester.pump();
      expect(_displayedImageBytes(tester), _transparentPngBytes);

      text.value =
          '''
```mermaid
$firstCode
B-->
''';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(_displayedImageBytes(tester), _transparentPngBytes);

      text.value = String.fromCharCodes(text.value.codeUnits);
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(_displayedImageBytes(tester), _transparentPngBytes);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows Mermaid code when bitmap rendering is unsupported',
    (tester) async {
      addTearDown(MermaidImageCache.clear);
      addTearDown(() => debugMermaidBitmapRenderOverride = null);
      MermaidImageCache.clear();
      debugMermaidBitmapRenderOverride = (code, isDark, themeVars) async {
        return MermaidBitmapRenderResult.unsupported();
      };

      await tester.pumpWidget(
        _markdownHarness('''
```mermaid
graph TD
A-->B
''', streaming: true),
      );
      await tester.pump();
      expect(
        _paragraphsWith('Generating image', contains: false),
        hasLength(1),
      );

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();

      expect(_paragraphsWith('Generating image', contains: false), isEmpty);
      expect(find.byType(Image), findsNothing);
      expect(_paragraphsWith('graph TD', contains: true), hasLength(1));
      expect(_paragraphsWith('Open Preview', contains: false), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps table body clipped inside shell',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
| Very long header | Another very long header | Third very long header |
| - | - | - |
| A very long value that should wrap inside the cell | Second long value | Third long value |
''', width: 320),
      );
      await tester.pump();

      final tableBlock = find.byType(MarkstreamTableBlock);
      final body = find.byType(Table);
      final blockRect = tester.getRect(tableBlock);
      final bodyRect = tester.getRect(body);

      expect(bodyRect.left, greaterThanOrEqualTo(blockRect.left));
      expect(bodyRect.right, lessThanOrEqualTo(blockRect.right));
    },
  );

  testWidgets('MarkdownWithCodeHighlight applies app font to table text', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness(
      initial: const {'display_app_font_family_v1': 'Courier'},
    );
    await tester.pumpWidget(
      _markdownHarness(
        '''
| Name | Value |
| - | - |
| Alpha | Beta |
''',
        width: 360,
        businessPreferences: harness.preferences,
      ),
    );
    await tester.pump();

    final tableBlock = find.byType(MarkstreamTableBlock);
    final richTexts = tester.widgetList<RichText>(
      find.descendant(of: tableBlock, matching: find.byType(RichText)),
    );

    expect(
      richTexts.any((widget) => widget.text.style?.fontFamily == 'Courier'),
      isTrue,
    );
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps escaped and math pipes inside table cells',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
| 项目 | 左对齐 | 居中 | 右对齐 |
| :--- | :--- | :---: | ---: |
| 普通文本 | alpha | beta | 123 |
| 粗斜代码 | **bold** | *italic* | `code` |
| 转义竖线 | a \| b | c \| d | 456 |
| 行内数学 | $a+b$ | $\|x\|=1$ | $P(A\mid B)$ |
'''),
      );
      await tester.pump();

      final table = tester.widget<Table>(find.byType(Table).first);
      expect(table.children, hasLength(5));
      expect(table.children.map((row) => row.children.length), everyElement(4));
      expect(_findMathWidget(), findsNWidgets(3));

      final richTextPlainText = tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(Table),
              matching: find.byType(RichText),
            ),
          )
          .map((widget) => widget.text.toPlainText());
      final tableText = richTextPlainText.join('\n');

      expect(tableText, contains('a | b'));
      expect(tableText, contains('c | d'));
      expect(tableText, isNot(contains(r'a \| b')));
      expect(tableText, isNot(contains(r'c \| d')));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps dollar signs inside table code',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      try {
        _overrideMarkdownTablePlatform(TargetPlatform.android);
        await tester.pumpWidget(
          _markdownHarness(r'''
| 对比点 | 行内 `$...$` | 行间 `$$...$$` |
|--------|-------------|---------------|
| 是否换行 | 不换行 | 换行 |
''', width: 360),
        );
        await tester.pump();

        final tableBlock = find.byType(MarkstreamTableBlock);
        expect(tableBlock, findsOneWidget);
        final richTextPlainText = tester
            .widgetList<RichText>(
              find.descendant(of: tableBlock, matching: find.byType(RichText)),
            )
            .map((widget) => widget.text.toPlainText());
        final plainText = richTextPlainText.join('\n');

        expect(plainText, contains(r'$...$'));
        expect(plainText, contains(r'$$...$$'));
        expect(plainText, isNot(contains('___CODE_DOLLAR_MASK___')));
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight uses flutter_math_fork for inline and block math',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('Inline \\(a^2+b^2=c^2\\)\n\n\\[E=mc^2\\]'),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(2));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight forwards Windows CJK fonts to math fallbacks',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          _markdownHarness(
            r'出现 \(0 = \text{非零常数的矛盾}\)',
            theme: buildLightThemeForScheme(ThemePalettes.defaultPalette.light),
          ),
        );
        await tester.pump();

        final cjkGlyph = markdownParagraphs(
          tester,
        ).firstWhere((widget) => widget.text.toPlainText() == '非');

        expect(cjkGlyph.text.style?.fontFamily, contains('KaTeX_Main'));
        expect(
          cjkGlyph.text.style?.fontFamilyFallback,
          containsAllInOrder(kWindowsFontFamilyFallback),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('MarkdownWithCodeHighlight baseline-aligns inline math', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(r'Text before \(a+b\) text after'),
    );
    await tester.pump();

    final mathSpans = _widgetSpansFromRichText(tester)
        .where(
          (span) => find
              .descendant(
                of: find.byWidget(span.child),
                matching: _findMathWidget(),
              )
              .evaluate()
              .isNotEmpty,
        )
        .toList();

    expect(mathSpans, hasLength(1));
    expect(mathSpans.single.alignment, PlaceholderAlignment.baseline);
    expect(mathSpans.single.baseline, TextBaseline.alphabetic);
    expect(
      find.ancestor(
        of: _findMathWidget(),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'MarkdownWithCodeHighlight expands line height for tall inline math',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'相对论动量公式：$p = \frac{mv}{\sqrt{1 - \frac{v^2}{c^2}}}$',
        ),
      );
      await tester.pump();

      final mathSpans = _widgetSpansFromRichText(tester)
          .where(
            (span) => find
                .descendant(
                  of: find.byWidget(span.child),
                  matching: _findMathWidget(),
                )
                .evaluate()
                .isNotEmpty,
          )
          .toList();

      expect(mathSpans, hasLength(1));
      expect(mathSpans.single.alignment, PlaceholderAlignment.baseline);
      expect(mathSpans.single.baseline, TextBaseline.alphabetic);

      final paragraph = _paragraphContaining('相对论动量公式');
      final mathBox = tester.renderObject<RenderBox>(_findMathWidget());
      expect(mathBox.size.height, greaterThan(30));
      expect(paragraph.size.height, greaterThanOrEqualTo(mathBox.size.height));
    },
  );

  testWidgets('MarkdownWithCodeHighlight keeps dollar math switch scoped', (
    tester,
  ) async {
    final harness = await createBusinessTestHarness(
      initial: const {'display_enable_dollar_latex_v1': false},
    );
    await tester.pumpWidget(
      _markdownHarness(
        r'Inline $a+b$ and \(c+d\)',
        businessPreferences: harness.preferences,
      ),
    );
    await tester.pump();

    expect(_findMathWidget(), findsOneWidget);
    expect(_paragraphsWith(r'$a+b$', contains: true), hasLength(1));
  });

  testWidgets(
    r'MarkdownWithCodeHighlight renders escaped-pipe dollar math as math',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'已知 $q$ 是 $\mathbb{R}^n$ 上的多项式。对所有满足 $\|x\|=1$ 的 $x$，有 $p(x)=q(x)$。',
        ),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(5));
      expect(_paragraphsWith(r'\|x\|=1', contains: true), isEmpty);
      expect(_paragraphsWith(r'\lVert x \rVert', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders list dollar math with literal pipes',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
- 向量点积：$\mathbf{a} \cdot \mathbf{b} = |\mathbf{a}||\mathbf{b}|\cos\theta$
- 矢量叉乘：$\mathbf{a} \times \mathbf{b} = |\mathbf{a}||\mathbf{b}|\sin\theta \, \hat{n}$
- Bayes 公式：$P(A|B) = \frac{P(B|A)P(A)}{P(B)}$
- 向量模长：$|\mathbf{v}| = \sqrt{v_x^2 + v_y^2 + v_z^2}$
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(4));
      expect(_paragraphsWith(r'$\mathbf{a} \cdot', contains: true), isEmpty);
      expect(_paragraphsWith(r'$P(A|B)', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight follows GitHub-like dollar math boundaries',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
价格 $10 不渲染。

范围$\pm 2$ 有效。

标点：$x+y$。

空格 $a+b$ 有效。
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(3));
      expect(_paragraphsWith(r'$10', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$\pm 2$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$x+y$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$a+b$', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders compact dollar math next to Chinese prose',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'（$PaCO_2$ 降至 30）范围$\pm 2$，目标$SpO_2$。'),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(3));
      expect(_paragraphsWith(r'$PaCO_2$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$\pm 2$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$SpO_2$', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders numeric TeX dollar math without spanning prose',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'蕴含的能量高达 $9 \times 10^{16} \, \text{J}$，相当于约 2100 万吨 TNT 炸药的爆炸当量。太阳每秒将约 $4.3 \times 10^9 \, \text{kg}$ 的质量转化为能量',
        ),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(2));
      expect(_paragraphsWith(r'$9 \times', contains: true), isEmpty);
      expect(_paragraphsWith(r'$4.3 \times', contains: true), isEmpty);
      expect(_paragraphsWith('相当于约 2100 万吨 TNT', contains: true), hasLength(1));
      expect(
        _paragraphsWith(
          r'，相当于约 2100 万吨 TNT 炸药的爆炸当量。太阳每秒将约 $4.3',
          contains: true,
        ),
        isEmpty,
      );
    },
  );

  testWidgets(r'MarkdownWithCodeHighlight renders paren math with set braces', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(r'集合\(A = {x \in \mathbb{R} : x^2 < 4}\)等价于开区间。'),
    );
    await tester.pump();

    expect(_findMathWidget(), findsOneWidget);
    expect(_paragraphsWith(r'\(A =', contains: true), isEmpty);
    expect(_paragraphsWith('等价于开区间', contains: true), hasLength(1));
  });

  testWidgets(
    r'MarkdownWithCodeHighlight renders dollar math with escaped set braces',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'集合$A = \{x \in \mathbb{R} : x^2 < 4\}$等价于开区间。'),
      );
      await tester.pump();

      final mathWidgets = _mathWidgets(tester);
      expect(mathWidgets, hasLength(1));
      expect(mathWidgets.single.parseError, isNull);
      final encoded = _encodedMathTex(tester).single;
      expect(encoded, contains(r'\{'));
      expect(encoded, contains(r'\}'));
      expect(encoded, contains(r'\mathbb{R}'));
      expect(_paragraphsWith(r'\(A =', contains: true), isEmpty);
      expect(_paragraphsWith(r'$A =', contains: true), isEmpty);
      expect(_paragraphsWith('等价于开区间', contains: true), hasLength(1));
    },
  );

  test('code span closers do not treat backslashes as escapes', () {
    const source = r'`code\`';
    final node =
        const MarkdownParser().parse(source).children.single.children.single
            as CodeSpanNode;
    expect(node.code, 'code\\');
    expect(node.span.slice(source), source);
  });

  testWidgets(
    r'MarkdownWithCodeHighlight keeps escaped inline delimiters literal',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'\*literal\* and \*\*strong\*\* and \`code\` and [label\](https://example.com)',
        ),
      );
      await tester.pump();

      final spans = _resolvedTextSpansFromRichText(tester);
      final plainText = spans.map((span) => span.text).join();

      expect(
        plainText,
        contains(
          r'*literal* and **strong** and `code` and [label](https://example.com)',
        ),
      );
      expect(
        spans.where(
          (span) =>
              span.text.contains('literal') &&
              span.style.fontStyle == FontStyle.italic,
        ),
        isEmpty,
      );
      expect(
        spans.where(
          (span) =>
              span.text.contains('strong') &&
              span.style.fontWeight == FontWeight.bold,
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    r'MarkdownWithCodeHighlight renders paren math with literal special characters',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
在Markdown中#表示标题，但在公式中\(#\)是符号。
集合\({1, 2, 3}\)有三个元素。注意在LaTeX中花括号需要转义\({}\)。
序列\({a_n}_{n=1}^{\infty}\)收敛。
集合\(A = {x \in \mathbb{R} : x^2 < 4}\)等价于开区间。
'''),
      );
      await tester.pump();

      final mathWidgets = _mathWidgets(tester);
      expect(mathWidgets, hasLength(5));
      expect(
        mathWidgets.map((widget) => widget.parseError),
        everyElement(isNull),
      );
      final encoded = _encodedMathTex(tester);
      expect(encoded[0], contains(r'\#'));
      expect(encoded[1], contains(r'\{'));
      expect(encoded[1], contains(r'\}'));
      expect(encoded[2], contains(r'\{\}'));
      expect(encoded[3], contains(r'\{'));
      expect(encoded[3], contains(r'\}'));
      expect(encoded[3], contains(r'_{n=1}^{\infty}'));
      expect(encoded[4], contains(r'\{'));
      expect(encoded[4], contains(r'\}'));
      expect(encoded[4], contains(r'\mathbb{R}'));
      expect(_paragraphsWith(r'\(#\)', contains: true), isEmpty);
      expect(_paragraphsWith(r'\({1, 2, 3}\)', contains: true), isEmpty);
      expect(_paragraphsWith(r'\({}\)', contains: true), isEmpty);
      expect(
        _paragraphsWith(r'\({a_n}_{n=1}^{\infty}\)', contains: true),
        isEmpty,
      );
      expect(_paragraphsWith(r'\(A = {x \in', contains: true), isEmpty);
    },
  );

  testWidgets(
    r'MarkdownWithCodeHighlight keeps hex colors in inline math color commands',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
颜色\(\color{#FF5733}{A}\)，文字色\(\textcolor{#228B22}{B}\)，背景\(\colorbox{#197}{C}\)，符号\(#\)。
'''),
      );
      await tester.pump();

      final mathWidgets = _mathWidgets(tester);
      expect(mathWidgets, hasLength(4));
      expect(
        mathWidgets.map((widget) => widget.parseError),
        everyElement(isNull),
      );
      final encoded = _encodedMathTex(tester);
      expect(encoded[0].toLowerCase(), contains('ff5733'));
      expect(encoded[0], isNot(contains(r'\#FF5733')));
      expect(encoded[1].toLowerCase(), contains('228b22'));
      expect(encoded[1], isNot(contains(r'\#228B22')));
      expect(encoded[2], isNot(contains(r'\#197')));
      expect(encoded[3], contains(r'\#'));
      expect(
        _paragraphsWith(r'\(\color{#FF5733}{A}\)', contains: true),
        isEmpty,
      );
    },
  );

  testWidgets(
    r'MarkdownWithCodeHighlight renders nested ovalbox and operatorname expressions',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
标签\(\textbf{\small\colorbox{white}{\textcolor{#AEC6CF}{\ovalbox{\textcolor{#AEC6CF}{\textbf{示例文字}}}}}}\)。
函数\(\operatorname{Function}\left(x\right)\)&#x20;
'''),
      );
      await tester.pump();

      final mathWidgets = _mathWidgets(tester);
      expect(mathWidgets, hasLength(2));
      expect(
        mathWidgets.map((widget) => widget.parseError),
        everyElement(isNull),
      );
      expect(_paragraphsWith(r'\ovalbox', contains: true), isEmpty);
      expect(_paragraphsWith(r'\operatorname', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps literal double dollars from spanning prose',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'$\&$在LaTeX中需要转义，而$$符号通常用于块级公式。后文$a$$b$$c$。$x$$=$$1$。结束',
        ),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(7));
      expect(_paragraphsWith('在LaTeX中需要转义', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$$符号通常用于块级公式。后文', contains: true), hasLength(1));
      expect(_paragraphsWith(r'b$$c', contains: true), isEmpty);
      expect(_paragraphsWith(r'x$$=$$1', contains: true), isEmpty);
      expect(_paragraphsWith('结束', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps long inline math stress document stable',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
集合\(A = {x \in \mathbb{R} : x^2 < 4}\)等价于开区间$(-2, 2)$。

$\&$在LaTeX中需要转义，而$$符号通常用于块级公式。

> 费马大定理指出：当整数$n > 2$时，方程$x^n + y^n = z^n$没有正整数解。

$a$$b$$c$。$x$$=$$1$。

$f((x))$，$g([x])$，$h(\{x\})$，$\langle a, b \rangle$。
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsAtLeastNWidgets(14));
      expect(_paragraphsWith(r'\(A =', contains: true), isEmpty);
      expect(_paragraphsWith(r'$$符号通常用于块级公式', contains: true), hasLength(1));
      expect(_paragraphsWith(r'b$$c', contains: true), isEmpty);
      expect(_paragraphsWith(r'x$$=$$1', contains: true), isEmpty);
      expect(_paragraphsWith(r'$n > 2$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$f((x))$', contains: true), isEmpty);
      expect(_paragraphsWith('费马大定理指出', contains: true), hasLength(1));
      expect(_paragraphsWith('在LaTeX中需要转义', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight avoids common dollar math false positives',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
价格是 $50 到 $100。
开头空格：$ PaCO_2$。
结尾空格：$PaCO_2 $。
跨行：$PaCO_2
$。
有效：$PaCO_2$。
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsOneWidget);
      expect(_paragraphsWith(r'$50 到 $100', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$ PaCO_2$', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$PaCO_2 $', contains: true), hasLength(1));
      expect(_paragraphsWith(r'有效：$PaCO_2$', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight does not span malformed dollar math on one line',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'价格 $10 到 $100；开头空格 $ PaCO_2$；结尾空格 $PaCO_2 $。'),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNothing);
      expect(_paragraphsWith(r'$10 到 $100', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$ PaCO_2$', contains: true), hasLength(1));
      expect(_paragraphsWith(r'$PaCO_2 $', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders dollar math after prose punctuation',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
## 九、数学公式测试（需渲染器支持）

行内公式：$E = mc^2$

块级公式：

$$
\int_{a}^{b} f(x) \, dx = F(b) - F(a)
$$
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(2));
      expect(_paragraphsWith(r'$E = mc^2$', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders dollar math after Chinese punctuation',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(
          r'热力学第一定律本质上就是能量守恒定律：$\Delta U = Q - W$。其中 $Q$ 是系统吸收的热量，$W$ 是系统对外做的功，$\Delta U$ 是内能的变化。对于理想气体，其内能只与温度有关，即 $\Delta U = nC_v\Delta T$，其中 $n$ 为物质的量，$C_v$ 为定容摩尔热容。',
        ),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNWidgets(7));
      expect(_paragraphsWith(r'$\Delta U$', contains: true), isEmpty);
      expect(_paragraphsWith(r'$C_v$', contains: true), isEmpty);
    },
  );

  testWidgets('unfinished inline math stays literal until its closer arrives', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(r'公式正在输出：$E = mc', streaming: true),
    );
    await tester.pump();

    expect(_findMathWidget(), findsNothing);
    expect(
      _paragraphContaining(r'$E = mc').text.toPlainText(),
      contains(r'$E = mc'),
    );
  });

  testWidgets(
    'MarkdownWithCodeHighlight does not stall on closed streaming inline dollar math',
    (tester) async {
      final stopwatch = Stopwatch()..start();

      await tester.pumpWidget(
        _markdownHarness(r'''
**举例对比：**

- 行内：$\sum_{i=1}^{n} i$
''', streaming: true),
      );
      await tester.pump();

      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(_findMathWidget(), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  testWidgets(
    'MarkdownWithCodeHighlight does not stall on many unmatched inline dollar math openers',
    (tester) async {
      final text = List<String>.filled(
        2200,
        r' prose $unfinished_math_expression',
      ).join();
      final stopwatch = Stopwatch()..start();

      await tester.pumpWidget(_markdownHarness(text));
      await tester.pump();

      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(_findMathWidget(), findsNothing);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  testWidgets(
    r'MarkdownWithCodeHighlight does not stall on many unmatched inline paren math openers',
    (tester) async {
      final text = List<String>.filled(
        2200,
        r' prose \(unfinished_math_expression',
      ).join();
      final stopwatch = Stopwatch()..start();

      await tester.pumpWidget(_markdownHarness(text));
      await tester.pump();

      stopwatch.stop();
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(_findMathWidget(), findsNothing);
    },
    timeout: const Timeout(Duration(seconds: 10)),
  );

  testWidgets('MarkdownWithCodeHighlight preserves pipes inside table math', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(r'''
| A | B |
| - | - |
| $a$ | b |
| $a|b$ | c |
'''),
    );
    await tester.pump();

    expect(_findMathWidget(), findsNWidgets(2));
    final table = tester
        .widget<MarkstreamTableBlock>(find.byType(MarkstreamTableBlock))
        .node;
    expect(table.children.every((row) => row.children.length == 2), isTrue);
    expect(
      table.children.last.children.first.children
          .whereType<MathInlineNode>()
          .single
          .tex,
      'a|b',
    );
  });

  testWidgets(
    'MarkdownWithCodeHighlight disables all math rendering by setting',
    (tester) async {
      late SettingsProvider settings;

      await tester.pumpWidget(
        _settingsHarness(
          onSettingsReady: (value) => settings = value,
          child: const MarkdownWithCodeHighlight(
            text: r'Inline \(a+b\) and $$c+d$$',
          ),
        ),
      );
      await tester.pump();

      expect(_findMathWidget(), findsWidgets);

      await settings.setEnableMathRendering(false);
      await tester.pumpAndSettle();

      expect(_findMathWidget(), findsNothing);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight does not render math inside code blocks',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness(r'''
```dart
final price = "$12";
```
'''),
      );
      await tester.pump();

      expect(_findMathWidget(), findsNothing);
      expect(
        _paragraphsWith(r'final price = "$12";', contains: true),
        hasLength(1),
      );
    },
  );

  testWidgets('MarkstreamCodeContent 为已注册语言生成高亮 span', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: _HighlightFixture(
            'final value = 1;',
            language: 'dart',
            theme: {},
          ),
        ),
      ),
    );

    final richText = tester.widget<Text>(_codeTextFinder());
    final root = richText.textSpan! as TextSpan;
    final children = root.children ?? const <InlineSpan>[];

    expect(children, isNotEmpty);
    expect(children.length, greaterThan(1));
  });

  testWidgets('MarkstreamCodeContent 同内容父级重建时复用高亮 span', (tester) async {
    late StateSetter rebuild;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return const _HighlightFixture(
                'final value = 1;',
                language: 'dart',
                theme: {},
              );
            },
          ),
        ),
      ),
    );

    final before =
        (tester.widget<Text>(_codeTextFinder()).textSpan! as TextSpan).children;

    rebuild(() {});
    await tester.pump();

    final after =
        (tester.widget<Text>(_codeTextFinder()).textSpan! as TextSpan).children;

    expect(identical(before, after), isTrue);
  });

  testWidgets(
    'MarkstreamCodeContent skips synchronous highlighting on demand',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: _HighlightFixture(
              'final value = 1;',
              language: 'dart',
              theme: {},
              enableHighlight: false,
            ),
          ),
        ),
      );

      final richText = tester.widget<Text>(_codeTextFinder());
      final root = richText.textSpan! as TextSpan;
      expect(root.toPlainText(), 'final value = 1;');
      expect(root.children, isNull);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight highlights unclosed code fences after streaming stops',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
```dart
final value = 1;
'''),
      );
      await tester.pump();

      final richText = tester.widget<Text>(
        find.descendant(
          of: find.byType(MarkstreamCodeContent),
          matching: _codeTextFinder(),
        ),
      );
      final root = richText.textSpan! as TextSpan;
      final children = root.children ?? const <InlineSpan>[];

      expect(children.length, greaterThan(1));
    },
  );

  testWidgets('MarkdownWithCodeHighlight renders code block actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('''
```dart
void main() {}
```
'''),
    );
    await tester.pump();

    expect(find.byTooltip('Save as file'), findsOneWidget);
    expect(find.byTooltip('Copy'), findsOneWidget);
    expect(_paragraphsWith('dart', contains: false), hasLength(1));
  });

  test('fenced code does not close on an info-string fence line', () {
    for (final item in const [
      ('```', '```', '```dart\na\n``` not-a-closer\nfollowing\n```'),
      ('~~~', '~~~', '~~~\na\n~~~ not-a-closer\nfollowing\n~~~'),
      ('````', '````', '````dart\na\n```` not-a-closer\nfollowing\n````'),
      ('~~~~', '~~~~', '~~~~\na\n~~~~ not-a-closer\nfollowing\n~~~~'),
      ('````', '```', '````dart\na\n``` not-a-closer\nfollowing\n````'),
    ]) {
      final node =
          const MarkdownParser().parse(item.$3).children.single
              as CodeBlockNode;
      expect(node.span.slice(item.$3), item.$3);
      expect(node.code, contains('not-a-closer'));
      expect(node.code, contains('following'));
    }
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps an info-string fence line inside the code block',
    (tester) async {
      for (final source in const [
        '```dart\na\n``` not-a-closer\nfollowing\n```',
        '~~~\na\n~~~ not-a-closer\nfollowing\n~~~',
        '````dart\na\n```` not-a-closer\nfollowing\n````',
      ]) {
        await tester.pumpWidget(_markdownHarness(source));
        await tester.pump();
        expect(
          find.descendant(
            of: find.byType(MarkstreamCodeContent),
            matching: find.textContaining('not-a-closer'),
          ),
          findsOneWidget,
          reason: source,
        );
        expect(
          find.descendant(
            of: find.byType(MarkstreamCodeContent),
            matching: find.textContaining('following'),
          ),
          findsOneWidget,
          reason: source,
        );
      }
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight keeps details tags literal in html code blocks',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
```html
<!DOCTYPE html>
<html>
<body>
<details>
  <summary>点击展开/折叠内容</summary>
  <p>这里是可以折叠的内容。</p>
</details>
</body>
</html>
```
'''),
      );
      await tester.pump();

      expect(_paragraphsWith('html', contains: false), hasLength(1));
      expect(
        find.descendant(
          of: find.byType(MarkstreamCodeContent),
          matching: find.textContaining('<details>'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(MarkstreamCodeContent),
          matching: find.textContaining('<summary>点击展开/折叠内容</summary>'),
        ),
        findsOneWidget,
      );
      expect(_paragraphsWith('点击展开/折叠内容', contains: false), isEmpty);
      expect(find.byKey(const ValueKey('details-collapsed')), findsNothing);
      expect(
        find.byKey(const ValueKey('markstream-details-body')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight toggles auto-collapsed code block from header',
    (tester) async {
      final harness = await createBusinessTestHarness(
        initial: const {
          'display_auto_collapse_code_block_v1': true,
          'display_auto_collapse_code_block_lines_v1': 2,
        },
      );
      await tester.pumpWidget(
        _markdownHarness('''
```dart
line1
line2
line3
```
''', businessPreferences: harness.preferences),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_codeHeader(false), findsOneWidget);
      expect(_action(MarkstreamActionKind.expand), findsNothing);
      expect(
        tester
            .getRect(_codeHeader(false))
            .contains(tester.getCenter(find.text('dart'))),
        isTrue,
      );
      expect(_paragraphsWith('line3', contains: true), isEmpty);
      expect(_paragraphsWith('folded', contains: true), isEmpty);

      await tester.tap(
        _codeHeader(false).evaluate().isNotEmpty
            ? _codeHeader(false)
            : _codeHeader(true),
      );
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_codeHeader(false), findsNothing);
      expect(_paragraphsWith('line3', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows collapsed code tail fade when hidden lines exist',
    (tester) async {
      final harness = await createBusinessTestHarness(
        initial: const {
          'display_auto_collapse_code_block_v1': true,
          'display_auto_collapse_code_block_lines_v1': 2,
        },
      );
      await tester.pumpWidget(
        _markdownHarness('''
```dart
fade1
fade2
fade3
```
''', businessPreferences: harness.preferences),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('markstream-code-collapse-fade')),
        findsOneWidget,
      );
      expect(_paragraphsWith('fade3', contains: true), isEmpty);

      await tester.tap(
        _codeHeader(false).evaluate().isNotEmpty
            ? _codeHeader(false)
            : _codeHeader(true),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('markstream-code-collapse-fade')),
        findsNothing,
      );
      expect(_paragraphsWith('fade3', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight omits collapsed code tail fade without hidden lines',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
```dart
exact1
exact2
```
'''),
      );
      await tester.pumpAndSettle();

      expect(_codeHeader(true), findsOneWidget);

      expect(_codeHeader(false), findsNothing);
      expect(
        find.byKey(const ValueKey('markstream-code-collapse-fade')),
        findsNothing,
      );
      expect(_paragraphsWith('exact2', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight shows full code after auto-collapse is disabled',
    (tester) async {
      late SettingsProvider settings;

      await tester.pumpWidget(
        _settingsHarness(
          onSettingsReady: (value) => settings = value,
          child: const MarkdownWithCodeHighlight(
            text: '''
```dart
disable1
disable2
disable3
```
''',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_paragraphsWith('disable3', contains: true), hasLength(1));

      await settings.setAutoCollapseCodeBlockLines(2);
      await settings.setAutoCollapseCodeBlock(true);
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_paragraphsWith('disable3', contains: true), isEmpty);

      await settings.setAutoCollapseCodeBlock(false);
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_paragraphsWith('disable3', contains: true), hasLength(1));

      await tester.tap(
        _codeHeader(false).evaluate().isNotEmpty
            ? _codeHeader(false)
            : _codeHeader(true),
      );
      await tester.pumpAndSettle();

      expect(_codeHeader(false), findsOneWidget);
      expect(_paragraphsWith('disable3', contains: true), isEmpty);

      await tester.tap(
        _codeHeader(false).evaluate().isNotEmpty
            ? _codeHeader(false)
            : _codeHeader(true),
      );
      await tester.pumpAndSettle();

      expect(_codeHeader(false), findsNothing);
      expect(_paragraphsWith('disable3', contains: true), hasLength(1));
    },
  );

  testWidgets('MarkdownWithCodeHighlight keeps manual toggle while streaming', (
    tester,
  ) async {
    final streamText = ValueNotifier<String>('''
```dart
alpha1
alpha2
alpha3
```
''');
    final harness = await createBusinessTestHarness(
      initial: const {
        'display_auto_collapse_code_block_v1': true,
        'display_auto_collapse_code_block_lines_v1': 2,
      },
    );

    await tester.pumpWidget(
      _streamingMarkdownHarness(
        streamText,
        businessPreferences: harness.preferences,
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    expect(_paragraphsWith('Expand', contains: false), isEmpty);
    expect(_paragraphsWith('Collapse', contains: false), isEmpty);
    expect(_paragraphsWith('alpha3', contains: true), isEmpty);

    await tester.tap(
      _codeHeader(false).evaluate().isNotEmpty
          ? _codeHeader(false)
          : _codeHeader(true),
    );
    await tester.pumpAndSettle();

    streamText.value = '''
```dart
alpha1
alpha2
alpha3
alpha4
```
''';
    await tester.pumpAndSettle();

    expect(_paragraphsWith('Expand', contains: false), isEmpty);
    expect(_paragraphsWith('Collapse', contains: false), isEmpty);
    expect(_paragraphsWith('alpha4', contains: true), hasLength(1));

    await tester.tap(
      _codeHeader(false).evaluate().isNotEmpty
          ? _codeHeader(false)
          : _codeHeader(true),
    );
    await tester.pumpAndSettle();

    streamText.value = '''
```dart
beta1
alpha2
alpha3
alpha4
alpha5
```
''';
    await tester.pumpAndSettle();

    expect(_paragraphsWith('Expand', contains: false), isEmpty);
    expect(_paragraphsWith('Collapse', contains: false), isEmpty);
    expect(_paragraphsWith('alpha5', contains: true), isEmpty);
  });

  testWidgets(
    'MarkdownWithCodeHighlight accepts fold tap during streaming rebuild',
    (tester) async {
      final streamText = ValueNotifier<String>('''
```dart
press1
press2
press3
```
''');
      final harness = await createBusinessTestHarness(
        initial: const {
          'display_auto_collapse_code_block_v1': true,
          'display_auto_collapse_code_block_lines_v1': 2,
        },
      );

      await tester.pumpWidget(
        _streamingMarkdownHarness(
          streamText,
          businessPreferences: harness.preferences,
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      final expandGesture = await tester.startGesture(
        tester.getCenter(_codeHeader(false)),
      );
      streamText.value = '''
```dart
press1
press2
press3
press4
```
''';
      await tester.pump();
      await expandGesture.up();
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_paragraphsWith('press4', contains: true), hasLength(1));

      final collapseGesture = await tester.startGesture(
        tester.getCenter(_codeHeader(true)),
      );
      streamText.value = '''
```dart
press1
press2
press3
press4
press5
```
''';
      await tester.pump();
      await collapseGesture.up();
      await tester.pumpAndSettle();

      expect(_paragraphsWith('Expand', contains: false), isEmpty);
      expect(_paragraphsWith('Collapse', contains: false), isEmpty);
      expect(_paragraphsWith('press5', contains: true), isEmpty);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders wrapped details collapsed then expands',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
<theater>
<details><summary>更多信息</summary>隐藏内容</details>
</theater>
返回 List<String> 给 <username>
'''),
      );
      await tester.pump();

      expect(
        _paragraphsWith(RegExp(r'</?theater>'), contains: true),
        hasLength(2),
      );
      expect(
        _paragraphsWith('返回 List<String> 给 <username>', contains: true),
        hasLength(1),
      );
      expect(_paragraphsWith('更多信息', contains: false), hasLength(1));
      expect(_paragraphsWith('隐藏内容', contains: false), isEmpty);

      await tester.tap(find.text('更多信息'));
      await tester.pumpAndSettle();

      expect(_paragraphsWith('隐藏内容', contains: false), hasLength(1));

      await tester.tap(find.text('更多信息'));
      await tester.pumpAndSettle();

      expect(_paragraphsWith('隐藏内容', contains: false), isEmpty);
    },
  );

  testWidgets('switching details styles keeps manually expanded folds open', (
    tester,
  ) async {
    late SettingsProvider settings;
    await tester.pumpWidget(
      _settingsHarness(
        onSettingsReady: (value) => settings = value,
        child: const MarkdownWithCodeHighlight(
          text: '''
<details><summary>Markdown fold</summary>Markdown body</details>

<div><details><summary>HTML fold</summary>HTML body</details></div>
''',
        ),
      ),
    );
    await settings.loaded;
    await tester.pumpAndSettle();
    final blocks = find.byType(MarkstreamDetailsBlock);
    final body = find.byKey(const ValueKey('markstream-details-body'));
    final modern = tester.widget<MarkstreamDetailsBlock>(blocks.first).theme;
    expect(blocks, findsNWidgets(2));
    expect(body, findsNothing);
    await tester.tap(find.text('Markdown fold'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HTML fold'));
    await tester.pumpAndSettle();
    expect(body, findsNWidgets(2));

    for (final legacy in [true, false]) {
      await settings.setUseLegacyDetailsBlockStyle(legacy);
      await tester.pumpAndSettle();
      expect(body, findsNWidgets(2));
      for (final block in tester.widgetList<MarkstreamDetailsBlock>(blocks)) {
        expect(
          block.theme.details,
          legacy ? isNot(modern.details) : modern.details,
        );
        expect(block.theme.code, modern.code);
      }
    }
    await tester.tap(find.text('Markdown fold'));
    await tester.pumpAndSettle();
    expect(body, findsOneWidget);
  });

  testWidgets('details AST and widget share tokenization', (tester) async {
    Future<void> expectShared({
      required String source,
      required bool isDetails,
      String? summary,
      String? hiddenBody,
      String? visibleText,
      bool open = false,
    }) async {
      final document = const MarkdownParser().parse(source);
      final pending = <MarkdownNode>[document];
      var hasDetails = false;
      while (pending.isNotEmpty) {
        final node = pending.removeLast();
        if (node is DetailsNode ||
            node is HtmlElementNode && node.tag == 'details') {
          hasDetails = true;
        }
        pending.addAll(node.children);
      }
      expect(hasDetails, isDetails, reason: source);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_markdownHarness(source));
      await tester.pump();
      final details = find.byWidgetPredicate(
        (widget) => widget is MarkstreamDetailsBlock,
      );
      if (!isDetails) {
        expect(details, findsNothing);
        if (visibleText != null) {
          expect(_paragraphsWith(visibleText, contains: true), isNotEmpty);
        }
        return;
      }
      expect(details, findsOneWidget);
      if (summary != null) {
        expect(_paragraphsWith(summary, contains: false), hasLength(1));
      }
      if (hiddenBody == null) return;
      expect(
        _paragraphsWith(hiddenBody, contains: true),
        open ? isNotEmpty : isEmpty,
      );
      if (open) return;
      await tester.tap(find.text(summary!));
      await tester.pumpAndSettle();
      expect(_paragraphsWith(hiddenBody, contains: true), isNotEmpty);
    }

    await expectShared(
      source:
          '<details>\n<summary>s</summary>\nUse `<details>` here\n\nmore\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source: '<details><summary>s</summary>body</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'body',
    );
    await expectShared(
      source: '<details\nopen>\n<summary>s</summary>\n\nbody\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'body',
      open: true,
    );
    await expectShared(
      source:
          '<details>\n<summary>outer</summary>\n'
          'prefix <details>\n<summary>inner</summary>\n\n'
          'inner body\n</details>\n\nouter body\n</details>',
      isDetails: true,
      summary: 'outer',
      hiddenBody: 'outer body',
    );
    await expectShared(
      source: '<details><summary>Use `<details>`</summary>\n\nbody\n</details>',
      isDetails: true,
    );
    await expectShared(
      source: _nestedDetailsHtml(6),
      isDetails: true,
      summary: 'L1',
      hiddenBody: 'L2',
    );
    await expectShared(
      source: '<DETAILS><SUMMARY>s</SUMMARY>more</DETAILS>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source: '<Details><Summary>s</Summary>more</Details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source:
          '<details>\n<summary>s</summary>\n<details.foo>\n\nmore\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source: '<details>\n<summary>s</summary>\n<details/>\n\nmore\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source:
          '<details>\n<summary>s</summary>\nsee <details\n\nmore\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source:
          '<details>\n<summary>s</summary>\n'
          'Use `<details.foo>` and `<DETAILS>` here\n\nmore\n</details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'more',
    );
    await expectShared(
      source: r'<details><summary>s</summary>`x`<details>y`</details>',
      isDetails: true,
      summary: 's',
    );
    await expectShared(
      source: r'<details><summary>s</summary>`x```<details>y`</details>',
      isDetails: true,
      summary: 's',
    );
    await expectShared(
      source: r'<details><summary>s</summary>``x``<details>y``</details>',
      isDetails: true,
      summary: 's',
    );
    await expectShared(
      source: '<details><summary>s</summary>before <details missing </details>',
      isDetails: true,
      summary: 's',
      hiddenBody: 'before',
    );
  });

  testWidgets('inline code keeps a literal less-than and U+E002', (
    tester,
  ) async {
    Future<void> expectUnmasked({
      required String source,
      required String visible,
      bool expectDetails = false,
    }) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_markdownHarness(source));
      await tester.pump();
      final data = tester
          .widgetList<MarkstreamView>(find.byType(MarkstreamView))
          .map((widget) => widget.source)
          .join('\n');
      expect(find.byType(MarkstreamView), findsWidgets);
      expect(data, isNot(contains('\uE002')));
      final details = find.byWidgetPredicate(
        (widget) => widget is MarkstreamDetailsBlock,
      );
      expect(details, expectDetails ? findsOneWidget : findsNothing);
      if (expectDetails) {
        expect(_paragraphsWith(visible, contains: true), isEmpty);
        await tester.tap(find.text('s'));
        await tester.pumpAndSettle();
      } else {
        expect(data, contains(visible));
      }
      expect(_paragraphsWith(visible, contains: true), isNotEmpty);
    }

    await expectUnmasked(source: 'Use `a < b` now', visible: 'a < b');
    await expectUnmasked(source: r'Use ``a < b`` now', visible: 'a < b');
    await expectUnmasked(source: r'Use `<details>` here', visible: '<details>');
    await expectUnmasked(
      source: '<details><summary>s</summary>`a < b` still open',
      visible: 'a < b',
      expectDetails: true,
    );
    await expectUnmasked(
      source: '<details><summary>s</summary>\n\nUse `a < b` now\n</details>',
      visible: 'a < b',
      expectDetails: true,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_markdownHarness('hello \uE002 world'));
    await tester.pump();
    final privateData = tester
        .widget<MarkstreamView>(find.byType(MarkstreamView))
        .source;
    expect(privateData, contains('\uE002'));
    expect(privateData, isNot(contains('hello < world')));
    expect(_paragraphsWith('hello \uE002 world', contains: true), isNotEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_markdownHarness('Use `a \uE002 b` now'));
    await tester.pump();
    expect(_paragraphsWith('a \uE002 b', contains: false), isNotEmpty);
    expect(
      tester.widget<MarkstreamView>(find.byType(MarkstreamView)).source,
      contains('\uE002'),
    );
  });

  testWidgets('details preserve nested, open and adjacent source boundaries', (
    tester,
  ) async {
    Finder detailsFinder() =>
        find.byWidgetPredicate((widget) => widget is MarkstreamDetailsBlock);

    Future<String> pumpSource(String source) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_markdownHarness(source));
      await tester.pump();
      return tester
          .widgetList<MarkstreamView>(find.byType(MarkstreamView))
          .map((widget) => widget.source)
          .join('\n');
    }

    const nestedUnclosed =
        '<details>\n<summary>A</summary>\nunclosed\n'
        '<details><summary>B</summary>body B</details>';
    var data = await pumpSource(nestedUnclosed);
    expect(detailsFinder(), findsOneWidget);
    expect(data, nestedUnclosed);
    expect(_paragraphsWith('body B', contains: true), isEmpty);
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(detailsFinder(), findsNWidgets(2));
    await tester.tap(find.text('B'));
    await tester.pumpAndSettle();
    expect(_paragraphsWith('body B', contains: true), isNotEmpty);

    data = await pumpSource(_nestedDetailsHtml(7));
    expect(detailsFinder(), findsOneWidget);
    expect(data, isNot(contains('\uE010')));
    expect(_paragraphsWith('L2', contains: false), isEmpty);

    const tailed = '<details><summary>s</summary>body</details> tail';
    data = await pumpSource(tailed);
    expect(detailsFinder(), findsOneWidget);
    expect(data, isNot(contains('\uE010')));
    expect(_paragraphsWith('tail', contains: true), isNotEmpty);

    data = await pumpSource('<details><summary>s</summary>body</details>  ');
    expect(detailsFinder(), findsOneWidget);
    expect(_paragraphsWith('s', contains: false), hasLength(1));

    const adjacent =
        '<details><summary>A</summary>a</details>'
        '<details><summary>B</summary>b</details>';
    data = await pumpSource(adjacent);
    expect(detailsFinder(), findsNWidgets(2));
    expect(data, isNot(contains('\uE010')));

    data = await pumpSource('  <details><summary>s</summary>body</details>');
    expect(detailsFinder(), findsOneWidget);
    expect(_paragraphsWith('s', contains: false), hasLength(1));

    const literal = '\uE010DETAILS0\uE011';
    data = await pumpSource(
      '<details><summary>real</summary>body</details>\n\n$literal',
    );
    expect(detailsFinder(), findsOneWidget);
    expect(_paragraphsWith('real', contains: false), hasLength(1));
    expect(data, contains(literal));
    expect(_paragraphsWith(literal, contains: true), isNotEmpty);
  });

  testWidgets('details render inside list, quote, table, and details body', (
    tester,
  ) async {
    Finder detailsFinder() =>
        find.byWidgetPredicate((widget) => widget is MarkstreamDetailsBlock);

    Future<void> expectFoldable(String source, String summary) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(_markdownHarness(source));
      await tester.pump();
      expect(detailsFinder(), findsWidgets);
      expect(_paragraphsWith(summary, contains: true), isNotEmpty);
      expect(_paragraphsWith('body', contains: true), isEmpty);
      await tester.tap(find.textContaining(summary, findRichText: true).first);
      await tester.pumpAndSettle();
      expect(_paragraphsWith('body', contains: true), isNotEmpty);
    }

    await expectFoldable(
      '- <details><summary>list</summary>body</details>',
      'list',
    );
    await expectFoldable(
      '> <details><summary>quote</summary>body</details>',
      'quote',
    );
    await expectFoldable(
      '| x |\n| --- |\n| <details><summary>cell</summary>body</details> |',
      'cell',
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      _markdownHarness(
        '<details><summary>outer</summary>\n\n'
        '<details><summary>inner</summary>body</details>\n'
        '</details>',
      ),
    );
    await tester.pump();
    await tester.tap(find.text('outer'));
    await tester.pumpAndSettle();
    expect(_paragraphsWith('inner', contains: false), hasLength(1));
    expect(_paragraphsWith('body', contains: true), isEmpty);
    await tester.tap(find.text('inner'));
    await tester.pumpAndSettle();
    expect(_paragraphsWith('body', contains: true), isNotEmpty);
  });

  testWidgets('details inside display math follow the math-rendering flag', (
    tester,
  ) async {
    Finder detailsFinder() =>
        find.byWidgetPredicate((widget) => widget is MarkstreamDetailsBlock);
    const source = '\$\$\n<details><summary>s</summary>body</details>\n\$\$';
    late SettingsProvider settings;

    await tester.pumpWidget(
      _settingsHarness(
        onSettingsReady: (value) => settings = value,
        child: const MarkdownWithCodeHighlight(text: source),
      ),
    );
    await tester.pump();
    expect(detailsFinder(), findsNothing);
    expect(_findMathWidget(), findsOneWidget);

    await settings.setEnableMathRendering(false);
    await tester.pumpAndSettle();
    expect(detailsFinder(), findsOneWidget);
    expect(_findMathWidget(), findsNothing);
    expect(_paragraphsWith('s', contains: false), hasLength(1));
  });

  testWidgets(
    'an unclosed display math block retains its literal details source',
    (tester) async {
      Finder detailsFinder() =>
          find.byWidgetPredicate((widget) => widget is MarkstreamDetailsBlock);
      await tester.pumpWidget(
        _markdownHarness('\$\$\n<details><summary>s</summary>body</details>'),
      );
      await tester.pump();
      expect(detailsFinder(), findsNothing);
      final doc = const MarkdownParser().parse(
        '\$\$\n<details><summary>s</summary>body</details>',
      );
      expect(doc.children.single, isA<MathBlockNode>());
      expect((doc.children.single as MathBlockNode).tex, contains('<details>'));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight renders nested details independently',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
开头文本

<details>
<summary>第一层折叠</summary>

普通内容...

<details>
<summary>第二层折叠</summary>

深藏的内容在这里！

</details>

</details>

结尾文本
'''),
      );
      await tester.pump();

      var richTexts = markdownParagraphs(tester);
      var plainText = richTexts.map((w) => w.text.toPlainText()).join('\n');

      expect(plainText, contains('开头文本'));
      expect(_paragraphsWith('第一层折叠', contains: false), hasLength(1));
      expect(_paragraphsWith('第二层折叠', contains: false), isEmpty);
      expect(_paragraphsWith('普通内容...', contains: false), isEmpty);
      expect(_paragraphsWith('深藏的内容在这里！', contains: false), isEmpty);

      await tester.tap(find.text('第一层折叠'));
      await tester.pumpAndSettle();

      richTexts = markdownParagraphs(tester);
      plainText = richTexts.map((w) => w.text.toPlainText()).join('\n');

      expect(plainText, contains('普通内容...'));
      expect(_paragraphsWith('第二层折叠', contains: false), hasLength(1));
      expect(_paragraphsWith('深藏的内容在这里！', contains: false), isEmpty);

      await tester.tap(find.text('第二层折叠'));
      await tester.pumpAndSettle();

      richTexts = markdownParagraphs(tester);
      plainText = richTexts.map((w) => w.text.toPlainText()).join('\n');

      expect(plainText, contains('深藏的内容在这里！'));
      expect(plainText, contains('结尾文本'));
      expect(plainText, isNot(contains('</details>')));
    },
  );

  testWidgets('MarkdownWithCodeHighlight renders basic inline HTML tags', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(
        '<p>第一段<br>第二行</p><p><a href="https://example.com">链接</a></p>',
      ),
    );
    await tester.pump();

    final richTexts = markdownParagraphs(tester);
    final plainText = richTexts.map((w) => w.text.toPlainText()).join('\n');

    expect(plainText, contains('第一段\n第二行'));
    expect(plainText, isNot(contains('<p>')));
    expect(plainText, isNot(contains('<br>')));
    expect(plainText, isNot(contains('<a href=')));
    expect(_paragraphsWith('链接', contains: false), hasLength(1));
  });

  testWidgets(
    'MarkdownWithCodeHighlight normalizes headings and table weight on Android',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          _markdownHarness(
            '# 一级标题\n\n## 二级标题\n\n这是 **粗体** 文本\n\n| 表头 |\n| --- |\n| 正文 |',
          ),
        );
        await tester.pump();

        final spans = _resolvedTextSpansFromRichText(tester);
        final strongSpan = spans.singleWhere((span) => span.text == '粗体');

        expect(strongSpan.style.fontWeight, FontWeight.w500);
        for (final text in ['一级标题', '二级标题', '表头']) {
          expect(
            spans.singleWhere((span) => span.text == text).style.fontWeight,
            FontWeight.w500,
          );
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('MarkdownWithCodeHighlight keeps p tag spacing compact', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('''
<p>这是一个 HTML 段落。</p>

<p>同一个 HTML 段落里的第一行<br>这里应该换到第二行。</p>
'''),
    );
    await tester.pump();

    final first = _paragraphContaining('这是一个 HTML 段落。');
    final next = _paragraphContaining('同一个 HTML 段落里的第一行');
    final gap =
        next.localToGlobal(Offset.zero).dy -
        first.localToGlobal(Offset(0, first.size.height)).dy;
    expect(gap, inInclusiveRange(0.0, 18.0));
    expect(next.text.toPlainText(), contains('第一行\n这里应该换到第二行。'));
  });

  testWidgets('MarkdownWithCodeHighlight keeps p to markdown spacing compact', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('''
<p>同一个 HTML 段落里的第一行<br>这里应该换到第二行。</p>

这里是普通 Markdown 链接：[Kelivo GitHub](https://github.com/kelivo/Kelivo)
'''),
    );
    await tester.pump();

    final first = _paragraphContaining('这里应该换到第二行。');
    final next = _paragraphContaining('这里是普通 Markdown 链接');
    final gap =
        next.localToGlobal(Offset.zero).dy -
        first.localToGlobal(Offset(0, first.size.height)).dy;
    expect(gap, inInclusiveRange(0.0, 18.0));
  });

  testWidgets('MarkdownWithCodeHighlight animates details collapse', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness('<details><summary>更多信息</summary>隐藏内容</details>'),
    );
    await tester.pump();

    expect(_paragraphsWith('隐藏内容', contains: false), isEmpty);

    await tester.tap(find.text('更多信息'));
    await tester.pumpAndSettle();

    expect(_paragraphsWith('隐藏内容', contains: false), hasLength(1));

    final expandedHeight = tester
        .getSize(find.byType(MarkstreamDetailsBlock))
        .height;
    await tester.tap(find.text('更多信息'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final midwayHeight = tester
        .getSize(find.byType(MarkstreamDetailsBlock))
        .height;
    expect(midwayHeight, lessThan(expandedHeight));

    await tester.pumpAndSettle();

    expect(_paragraphsWith('隐藏内容', contains: false), isEmpty);
    expect(
      tester.getSize(find.byType(MarkstreamDetailsBlock)).height,
      lessThan(midwayHeight),
    );
  });

  testWidgets('MarkdownWithCodeHighlight stretches short details body', (
    tester,
  ) async {
    await tester.pumpWidget(
      _markdownHarness(
        '<details open><summary>短内容</summary>短</details>',
        width: 360,
      ),
    );
    await tester.pump();

    final expandedSize = tester.getSize(
      find.byKey(const ValueKey('markstream-details-body')),
    );

    expect(expandedSize.width, closeTo(360, 2));
  });

  group('unified block and inline fills', () {
    double? fillAlpha(WidgetTester tester, Finder finder) {
      final container = tester.widget<Container>(finder);
      final decoration = container.decoration;
      expect(decoration, isA<BoxDecoration>());
      return (decoration as BoxDecoration).color?.a;
    }

    testWidgets('details block fill is composited with surface in dark mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _markdownHarness(
          '<details><summary>更多信息</summary>隐藏内容</details>',
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.indigo,
              brightness: Brightness.dark,
            ),
          ),
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pump();

      final block = find.byKey(const ValueKey('markstream-details-surface'));
      expect(block, findsOneWidget);
      expect(fillAlpha(tester, block), 1);
    });

    testWidgets('details block fill is composited with surface in light mode', (
      tester,
    ) async {
      await tester.pumpWidget(
        _markdownHarness('<details><summary>更多信息</summary>隐藏内容</details>'),
      );
      await tester.pump();

      final block = find.byKey(const ValueKey('markstream-details-surface'));
      expect(block, findsOneWidget);
      expect(fillAlpha(tester, block), 1);
    });

    testWidgets('table block fill is composited with surface', (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
| Name | Value |
| - | - |
| Alpha | Beta |
''', width: 360),
      );
      await tester.pump();

      final block = find.byType(MarkstreamTableBlock);
      expect(block, findsOneWidget);
      expect(
        tester
            .widget<MarkstreamTableBlock>(block)
            .theme
            .table
            .bodyBackgroundColor
            .a,
        1,
      );
    });

    testWidgets('default code block retains its original translucent fill', (
      tester,
    ) async {
      await tester.pumpWidget(_markdownHarness('```dart\nvoid main() {}\n```'));
      await tester.pump();

      final block = find.byKey(const ValueKey('markstream-code-surface'));
      expect(block, findsOneWidget);
      expect(fillAlpha(tester, block), .8);
    });

    testWidgets('inline code fill is translucent in light mode', (
      tester,
    ) async {
      await tester.pumpWidget(_markdownHarness('Body with `code`.'));
      await tester.pump();

      final chip = find.byType(InlineCodeCapsule);
      expect(chip, findsOneWidget);
      expect(
        tester.widget<InlineCodeCapsule>(chip).backgroundColor.a,
        closeTo(.06, .001),
      );
    });
  });

  testWidgets(
    'MarkdownWithCodeHighlight keeps full details around code blocks',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('''
这里是 HTML 链接：<a href="https://example.com">Example HTML link</a>

<details>
<summary>点击展开：次要信息</summary>

这里是折叠内容的第一段。

- details 内的 Markdown 列表
- details 内的 **加粗文本**

```dart
void main() {
  print('code block inside details');
}
```
</details>

<details open>
<summary>默认展开：open 属性</summary>

这一块带有 `open` 属性，初始状态应该直接展开。
</details>
'''),
      );
      await tester.pump();

      expect(
        _paragraphsWith('Example HTML link', contains: true),
        hasLength(1),
      );
      expect(_paragraphsWith('点击展开：次要信息', contains: false), hasLength(1));
      expect(_paragraphsWith('默认展开：open 属性', contains: false), hasLength(1));
      expect(_paragraphsWith('这一块带有 ', contains: true), isNotEmpty);
      expect(_paragraphsWith('这里是折叠内容的第一段。', contains: false), isEmpty);

      await tester.tap(find.text('点击展开：次要信息'));
      await tester.pumpAndSettle();

      final richTexts = markdownParagraphs(tester);
      final plainText = richTexts.map((w) => w.text.toPlainText()).join('\n');

      expect(plainText, contains('这里是折叠内容的第一段。'));
      expect(plainText, contains('details 内的 Markdown 列表'));
      expect(
        _paragraphsWith("print('code block inside details');", contains: true),
        hasLength(1),
      );
      expect(plainText, isNot(contains('<details>')));
      expect(plainText, isNot(contains('<a href=')));
    },
  );

  testWidgets(
    'MarkstreamCodeContent reuses parsed highlight nodes across remounts',
    (tester) async {
      debugResetHighlightNodeCache();
      addTearDown(debugResetHighlightNodeCache);

      Widget view(String source) => MaterialApp(
        home: Scaffold(
          body: _HighlightFixture(source, language: 'dart', theme: const {}),
        ),
      );

      await tester.pumpWidget(view('final lruCachedAlpha = 1;'));
      expect(debugHighlightParseCount, 1);

      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpWidget(view('final lruCachedAlpha = 1;'));
      expect(debugHighlightParseCount, 1);

      await tester.pumpWidget(view('final lruCachedBeta = 2;'));
      expect(debugHighlightParseCount, 2);
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight reuses built markdown until theme or font changes',
    (tester) async {
      late StateSetter rebuild;
      var dark = false;
      var fontSize = 15.5;

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences()),
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: buildLightThemeForScheme(
                  ThemePalettes.defaultPalette.light,
                ),
                darkTheme: buildDarkThemeForScheme(
                  ThemePalettes.defaultPalette.dark,
                ),
                themeMode: dark ? ThemeMode.dark : ThemeMode.light,
                home: Scaffold(
                  body: MarkdownWithCodeHighlight(
                    text: 'cached body text',
                    baseStyle: TextStyle(fontSize: fontSize, height: 1.5),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      InlineSpan builtMarkdown() =>
          _paragraphContaining('cached body text').text;

      final initial = builtMarkdown();

      rebuild(() {});
      await tester.pump();
      expect(identical(initial, builtMarkdown()), isTrue);

      rebuild(() => dark = true);
      await tester.pump();
      // MaterialApp animates theme changes; let the lerp finish.
      await tester.pump(const Duration(milliseconds: 300));
      final darkMarkdown = builtMarkdown();
      expect(
        (darkMarkdown as TextSpan).style?.color,
        tester
            .widget<MarkstreamView>(find.byType(MarkstreamView))
            .theme!
            .body
            .color,
      );
      expect(_paragraphsWith('cached body text', contains: true), hasLength(1));

      rebuild(() {});
      await tester.pump();
      expect(identical(darkMarkdown, builtMarkdown()), isTrue);

      rebuild(() => fontSize = 16.5);
      await tester.pump();
      expect(identical(darkMarkdown, builtMarkdown()), isFalse);
      expect(_paragraphsWith('cached body text', contains: true), hasLength(1));
    },
  );

  testWidgets(
    'MarkdownWithCodeHighlight rethemes code without reparsing highlight nodes',
    (tester) async {
      debugResetHighlightNodeCache();
      addTearDown(debugResetHighlightNodeCache);

      late StateSetter rebuild;
      var dark = false;

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences()),
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                theme: buildLightThemeForScheme(
                  ThemePalettes.defaultPalette.light,
                ),
                darkTheme: buildDarkThemeForScheme(
                  ThemePalettes.defaultPalette.dark,
                ),
                themeMode: dark ? ThemeMode.dark : ThemeMode.light,
                home: const Scaffold(
                  body: MarkdownWithCodeHighlight(
                    text: '```dart\nfinal rethemedValue = 42;\n```',
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      Set<Color?> codeSpanColors() {
        final richText = tester.widget<Text>(
          find.descendant(
            of: find.byType(MarkstreamCodeContent),
            matching: _codeTextFinder(),
          ),
        );
        final colors = <Color?>{};
        void walk(InlineSpan span) {
          if (span is! TextSpan) return;
          if (span.style?.color != null) colors.add(span.style!.color);
          span.children?.forEach(walk);
        }

        walk(richText.textSpan!);
        return colors;
      }

      final lightColors = codeSpanColors();
      expect(lightColors, isNotEmpty);
      expect(debugHighlightParseCount, 1);

      rebuild(() => dark = true);
      await tester.pump();
      // MaterialApp animates theme changes; let the lerp finish.
      await tester.pump(const Duration(milliseconds: 300));

      final darkColors = codeSpanColors();
      expect(debugHighlightParseCount, 1);
      expect(darkColors, isNotEmpty);
      expect(darkColors, isNot(lightColors));
    },
  );

  testWidgets(
    'streaming text between 512 and 4096 uses incremental markdown blocks',
    (tester) async {
      final paragraph = 'Streaming markdown paragraph for block split. ' * 6;
      final text = List<String>.generate(
        4,
        (index) => '$paragraph$index',
      ).join('\n\n');
      expect(text.length, greaterThanOrEqualTo(512));
      expect(text.length, lessThan(4096));

      await tester.pumpWidget(_markdownHarness(text, streaming: true));
      await tester.pump();

      expect(find.byType(BlockList), findsWidgets);
      final document = const MarkdownParser().parse(text, streaming: true);
      expect(document.children.whereType<ParagraphNode>(), hasLength(4));
      for (var index = 0; index < 4; index++) {
        expect(
          _paragraphsWith('$paragraph$index', contains: false),
          hasLength(1),
        );
      }
    },
  );

  testWidgets(
    '512+ streaming italic paragraphs keep every completed body visible',
    (tester) async {
      final padding = List<String>.generate(
        12,
        (index) => '前置段落$index：${'这是一段用于进入增量渲染路径的普通正文。' * 3}',
      ).join('\n\n');
      expect(padding.length, greaterThanOrEqualTo(512));
      const paragraphs = <String>[
        '*被窝裹住*',
        '*反而笑得更甜*',
        '*懒懒地、黏糊糊地*',
        '对……',
        '*摊平自己*',
        '*眯着眼*',
        '还要继续说。',
        '*伸了个懒腰*',
        '*然后理直气壮*',
        '你养我。',
        '*气音*',
        '……我要吃了。',
      ];
      final text = ValueNotifier<String>(padding);

      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      await tester.pump();

      final tail = paragraphs.join('\n\n');
      var source = padding;
      for (var end = 1; end <= tail.length; end++) {
        source = '$padding\n\n${tail.substring(0, end)}';
        text.value = source;
        await tester.pump();

        final plainText = markdownParagraphs(
          tester,
        ).map((widget) => widget.text.toPlainText()).join('\n');
        for (final completed in paragraphs.where(source.contains)) {
          expect(
            plainText,
            contains(completed.replaceAll('*', '')),
            reason: 'streaming prefix ending at tail code unit $end',
          );
        }
      }

      await tester.pumpWidget(_markdownHarness(source, width: 360));
      await tester.pump();
      final finishedPlainText = markdownParagraphs(
        tester,
      ).map((widget) => widget.text.toPlainText()).join('\n');
      for (final paragraph in paragraphs) {
        expect(finishedPlainText, contains(paragraph.replaceAll('*', '')));
      }
    },
  );

  testWidgets('streaming Markdown renders ATX headings from its AST', (
    tester,
  ) async {
    final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
    await tester.pumpWidget(
      _markdownHarness('$pad\n\n# Real heading\n\nNext', streaming: true),
    );
    await tester.pump();

    final markdown = tester.widget<MarkstreamView>(
      find.byType(MarkstreamView).first,
    );
    expect(
      const MarkdownParser()
          .parse(markdown.source!)
          .children
          .whereType<HeadingNode>()
          .map((node) => node.level),
      [1],
    );

    expect(_spanFontSize(tester, 'Real heading'), 15.5 * 1.45);
  });

  testWidgets(
    'body inherits custom ink while opaque blocks keep their paired scheme ink',
    (tester) async {
      final previousPlatform = debugDefaultTargetPlatformOverride;
      try {
        const inheritedInk = Color(0xFF224466);
        const themeInk = Color(0xFF112233);
        _overrideMarkdownTablePlatform(TargetPlatform.android);
        final baseTheme = ThemeData.light();
        final theme = baseTheme.copyWith(
          colorScheme: baseTheme.colorScheme.copyWith(onSurface: themeInk),
        );
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => SettingsProvider(createBusinessTestPreferences()),
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: theme,
              home: Scaffold(
                body: DefaultTextStyle.merge(
                  style: const TextStyle(color: inheritedInk),
                  child: const MarkdownWithCodeHighlight(
                    text: '''
# Real heading

Body copy with `code`.

| Theme table header |
| --- |
| Theme table body |

```text
Fenced code body
```
''',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          _paragraphContaining('Real heading').text.style?.color,
          inheritedInk,
        );
        expect(
          _paragraphContaining('Body copy with').text.style?.color,
          inheritedInk,
        );
        expect(
          tester.widget<Text>(find.text('code')).style?.color,
          themeInk.withValues(alpha: .92),
        );
        expect(
          _paragraphContaining('Theme table header').text.style?.color,
          themeInk,
        );
        expect(
          _paragraphContaining('Theme table body').text.style?.color,
          themeInk.withValues(alpha: .88),
        );
        final fencedCode = tester.widget<Text>(
          find.descendant(
            of: find.byType(MarkstreamCodeContent),
            matching: _codeTextFinder(),
          ),
        );
        expect(fencedCode.textSpan?.style?.color, themeInk);
      } finally {
        debugDefaultTargetPlatformOverride = previousPlatform;
      }
    },
  );

  testWidgets(
    'four-space hashes are not rendered as a heading on either path',
    (tester) async {
      final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
      final text = '$pad\n\n    # Not a heading\n\nNext';
      for (final streaming in const [true, false]) {
        await tester.pumpWidget(_markdownHarness(text, streaming: streaming));
        await tester.pump();
        expect(
          _spanFontSize(tester, 'Not a heading'),
          isNot(24),
          reason: streaming ? 'streaming' : 'finished',
        );
        final markdown = tester.widget<MarkstreamView>(
          find.byType(MarkstreamView).first,
        );
        expect(
          const MarkdownParser()
              .parse(markdown.source!)
              .children
              .whereType<HeadingNode>()
              .map((node) => node.level),
          isEmpty,
        );
      }
    },
  );

  testWidgets(
    'ATX enumeration rewrite does not cross a blank line into a list',
    (tester) async {
      final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
      final text = '$pad\n\n#\n\n1. item';
      for (final streaming in const [true, false]) {
        await tester.pumpWidget(_markdownHarness(text, streaming: streaming));
        await tester.pump();
        final plain = markdownParagraphs(
          tester,
        ).map((widget) => widget.text.toPlainText()).join('\n');
        expect(plain, isNot(contains('\u200C')), reason: '$streaming');
        expect(plain, contains('item'));
        expect(_spanFontSize(tester, 'item'), isNot(24));
      }
    },
  );

  testWidgets('a completed pipe row is not turned into a streaming table', (
    tester,
  ) async {
    final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
    final text = '$pad\n\n| a | b |\n\nNext paragraph';
    await tester.pumpWidget(_markdownHarness(text, streaming: true));
    await tester.pump();
    expect(find.byType(Table), findsNothing);
    expect(find.byType(Table), findsNothing);

    await tester.pumpWidget(_markdownHarness(text, streaming: false));
    await tester.pump();
    expect(find.byType(Table), findsNothing);
  });

  testWidgets(
    'parent rebuilds with new citation closures keep the same MarkstreamView',
    (tester) async {
      late StateSetter rebuild;
      var lookup = <String, String>{'96d0ed': '1'};
      var taps = 0;

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => SettingsProvider(createBusinessTestPreferences()),
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: MarkdownWithCodeHighlight(
                    text: 'See [cite:96d0ed]',
                    onCitationTap: (_) => taps++,
                    citationIndexResolver: (id) => lookup[id],
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      State<MarkstreamView> builtMarkdown() =>
          tester.state<State<MarkstreamView>>(find.byType(MarkstreamView));
      final initial = builtMarkdown();
      expect(_paragraphsWith('1', contains: false), hasLength(1));

      rebuild(() {});
      await tester.pump();
      expect(identical(initial, builtMarkdown()), isTrue);
      expect(_paragraphsWith('1', contains: false), hasLength(1));

      rebuild(() => lookup = <String, String>{'96d0ed': '7'});
      await tester.pump();
      expect(identical(initial, builtMarkdown()), isTrue);
      expect(_paragraphsWith('7', contains: false), hasLength(1));
      expect(_paragraphsWith('1', contains: false), isEmpty);

      await tester.tap(find.text('7'));
      expect(taps, 1);
    },
  );

  testWidgets(
    'image data URIs are not copied into the parsed markdown cache key',
    (tester) async {
      await tester.pumpWidget(
        _markdownHarness('![42x24]($_transparentPngDataUrl)', width: 160),
      );
      await tester.pump();

      final key = tester
          .widget<MarkstreamView>(find.byType(MarkstreamView))
          .key;
      expect(key?.toString() ?? '', isNot(contains('data:image')));
      expect(key?.toString() ?? '', isNot(contains('iVBORw0KGgo')));
      final image = tester.widget<Image>(find.byType(Image));
      final provider = image.image;
      expect(
        provider is ResizeImage ? provider.imageProvider : provider,
        isA<MemoryImage>(),
      );
    },
  );

  testWidgets('a later image is visible when opening an earlier cached image', (
    tester,
  ) async {
    final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
    const second = 'https://example.com/b.png';
    final text = ValueNotifier<String>(
      '![42x24]($_transparentPngDataUrl)\n\n$pad\n\n',
    );
    await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
    await tester.pump();

    text.value = '![42x24]($_transparentPngDataUrl)\n\n$pad\n\n\n![]($second)';
    await tester.pump();

    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();

    final viewer = tester.widget<ImageViewerPage>(find.byType(ImageViewerPage));
    expect(viewer.images, hasLength(2));
    expect(viewer.images.last, second);
  });

  testWidgets('HTML images join Markdown images in the source-order gallery', (
    tester,
  ) async {
    const second = 'https://example.com/b.png';
    await tester.pumpWidget(
      _markdownHarness(
        '<img src="$_transparentPngDataUrl" alt="First" width="42" height="24">\n\n'
        '![]($second)\n\n<img src="javascript:bad" alt="Unsafe">',
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    final viewer = tester.widget<ImageViewerPage>(find.byType(ImageViewerPage));
    expect(viewer.images, [_transparentPngDataUrl, second]);
    expect(viewer.initialIndex, 0);
  });

  testWidgets(
    'sibling list fragments do not collide on a literal placeholder token',
    (tester) async {
      const literal = '\uE0100:0\uE011';
      await tester.pumpWidget(
        _markdownHarness(
          '- <details><summary>real</summary>body</details>\n- $literal',
        ),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate((widget) => widget is MarkstreamDetailsBlock),
        findsOneWidget,
      );
      expect(_paragraphsWith('real', contains: false), hasLength(1));
      expect(_paragraphsWith(literal, contains: true), isNotEmpty);
    },
  );

  testWidgets('appending to the same tail keeps an expanded details open', (
    tester,
  ) async {
    final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
    final text = ValueNotifier<String>(
      '$pad\n\n<details><summary>s</summary>\n\nhidden\n</details>',
    );
    await tester.pumpWidget(_streamingMarkdownHarness(text));
    await tester.pump();

    await tester.tap(find.text('s'));
    await tester.pumpAndSettle();
    expect(_paragraphsWith('hidden', contains: true), isNotEmpty);

    text.value =
        '$pad\n\n<details><summary>s</summary>\n\nhidden\n</details>\n'
        'more from the same block';
    await tester.pump();
    expect(_paragraphsWith('hidden', contains: true), isNotEmpty);
    expect(
      _paragraphsWith('more from the same block', contains: true),
      isNotEmpty,
    );
  });

  testWidgets(
    'replacing a tail resets an expanded details instead of appending',
    (tester) async {
      final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
      final text = ValueNotifier<String>(
        '$pad\n\n<details><summary>s</summary>\n\nhidden\n</details>',
      );
      await tester.pumpWidget(_streamingMarkdownHarness(text));
      await tester.pump();

      await tester.tap(find.text('s'));
      await tester.pumpAndSettle();
      expect(_paragraphsWith('hidden', contains: true), isNotEmpty);

      text.value =
          '$pad\n\n<details><summary>other</summary>\n\nhidden\n</details>';
      await tester.pump();
      expect(_paragraphsWith('other', contains: false), hasLength(1));
      expect(_paragraphsWith('hidden', contains: true), isEmpty);
    },
  );

  testWidgets(
    'appending an image keeps an earlier expanded details open and shows the new image',
    (tester) async {
      final pad = 'Body. ${'The rain kept falling on the quiet street. ' * 16}';
      const second = 'https://example.com/b.png';
      final text = ValueNotifier<String>(
        '<details><summary>s</summary>\n\nhidden\n</details>\n\n'
        '![42x24]($_transparentPngDataUrl)\n\n$pad\n\n',
      );
      await tester.pumpWidget(_streamingMarkdownHarness(text, width: 360));
      await tester.pump();

      expect(_paragraphsWith('hidden', contains: true), isEmpty);
      await tester.tap(find.text('s'));
      await tester.pumpAndSettle();
      expect(_paragraphsWith('hidden', contains: true), isNotEmpty);

      text.value =
          '<details><summary>s</summary>\n\nhidden\n</details>\n\n'
          '![42x24]($_transparentPngDataUrl)\n\n$pad\n\n\n![]($second)';
      await tester.pump();
      expect(_paragraphsWith('hidden', contains: true), isNotEmpty);

      await tester.tap(find.byType(Image).first);
      await tester.pumpAndSettle();
      final viewer = tester.widget<ImageViewerPage>(
        find.byType(ImageViewerPage),
      );
      expect(viewer.images, hasLength(2));
      expect(viewer.images.last, second);
    },
  );
}

double? _spanFontSize(WidgetTester tester, String text) {
  for (final span in _resolvedTextSpansFromRichText(tester)) {
    if (span.text.contains(text)) return span.style.fontSize;
  }
  return null;
}

Future<Uint8List> _pngRgbaPixels(Uint8List pngBytes) async {
  final codec = await ui.instantiateImageCodec(pngBytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
