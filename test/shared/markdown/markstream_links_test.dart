import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:Kelivo/shared/markdown/markdown_with_code_highlight.dart';
import 'package:Kelivo/shared/markdown/markdown_image_sources.dart';
import 'package:Kelivo/shared/markdown/citation_syntax.dart';
import 'package:Kelivo/shared/widgets/app_selection_area.dart';
import 'package:markstream/markstream.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/link.dart';
// ignore: depend_on_referenced_packages
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'markstream_adapters_test.dart' show host;

class _Launcher extends UrlLauncherPlatform {
  final launched = <String>[];
  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

Offset _labelCenter(String label) {
  RenderParagraph? paragraph;
  void visit(RenderObject object) {
    if (object is RenderParagraph &&
        object.text.toPlainText().contains(label)) {
      paragraph = object;
    }
    object.visitChildren(visit);
  }

  for (final view in RendererBinding.instance.renderViews) {
    visit(view);
  }
  final p = paragraph!;
  final start = p.text.toPlainText().indexOf(label);
  final rect = p
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + 1),
      )
      .first
      .toRect();
  return p.localToGlobal(rect.center);
}

void main() {
  testWidgets('encoded workspace filenames are readable on hover', (
    tester,
  ) async {
    const url = 'kelivo://workspace/%E4%BD%A0%E5%A5%BD%23.md';
    await tester.pumpWidget(
      host(const MarkdownWithCodeHighlight(text: '[file]($url)')),
    );
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    await mouse.moveTo(_labelCenter('file'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('kelivo://workspace/你好%23.md'), findsOneWidget);
    await mouse.removePointer();
    await tester.pump();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('selecting the message excludes the visible link preview', (
    tester,
  ) async {
    const url = 'https://example.org/document?q=1#overview';
    SelectedContent? selected;
    await tester.pumpWidget(
      host(
        SelectionArea(
          onSelectionChanged: (content) => selected = content,
          child: const MarkdownWithCodeHighlight(
            text: 'Before [the article]($url) after.',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    await mouse.moveTo(_labelCenter('the article'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(url), findsOneWidget);
    tester
        .state<SelectableRegionState>(find.byType(SelectableRegion))
        .selectAll(SelectionChangedCause.keyboard);
    await tester.pump();
    expect(selected?.plainText, 'Before the article after.');
    await mouse.removePointer();
    await tester.pump();
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  test(
    'citations resolve exact IDs before numeric indices and literal URLs',
    () {
      final urls = citationUrlLookup([
        {'id': '1', 'index': 2, 'url': 'https://example.org/id'},
        {'id': 'result', 'index': 1, 'url': 'https://example.org/index'},
        {'id': 'older', 'index': 1, 'url': 'https://example.org/older'},
      ]);
      expect(resolveCitationUrl(urls, '1'), 'https://example.org/id');
      expect(resolveCitationUrl(urls, '01'), 'https://example.org/index');
      expect(
        resolveCitationUrl(urls, 'https://example.org/raw'),
        'https://example.org/raw',
      );
      expect(resolveCitationUrl(urls, 'missing'), isNull);
    },
  );

  testWidgets(
    'desktop links and citation chips preview, copy and open the same destination',
    (tester) async {
      const report = 'reports.example.org/👩‍💻?q=نیم‌فاصله#part';
      final reportUrl = Uri.parse('https://$report').toString();
      final previous = UrlLauncherPlatform.instance, launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);
      final copies = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copies.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      var parentMenus = 0;
      await tester.pumpWidget(
        host(
          Padding(
            padding: const EdgeInsets.only(top: 150),
            child: GestureDetector(
              onSecondaryTapDown: (_) => parentMenus++,
              child: AppSelectionArea(
                child: MarkdownWithCodeHighlight(
                  text:
                      'Read [the **article**](//example.org/a?q=1#section), '
                      '[`sample code`](https://example.org/code), and [cite:report].',
                  citationIndexResolver: (_) => '2',
                  citationUrlResolver: (_) => report,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await mouse.addPointer(location: const Offset(700, 500));
      Future<void> rightClick(Offset position) async {
        await mouse.down(position);
        await tester.pump(const Duration(milliseconds: 160));
        await mouse.up();
        await tester.pumpAndSettle();
      }

      for (final (label, url) in [
        ('article', 'https://example.org/a?q=1#section'),
        ('sample code', 'https://example.org/code'),
        ('2', reportUrl),
      ]) {
        final point = label == '2'
            ? tester.getCenter(
                find.descendant(
                  of: find.byType(CitationScope),
                  matching: find.text(label),
                ),
              )
            : _labelCenter(label);
        await mouse.moveTo(point);
        await tester.pump(const Duration(seconds: 1));
        expect(
          find.text(label == '2' ? 'https://$report' : url),
          findsOneWidget,
        );
        final previousOpens = launcher.launched.length;
        await rightClick(point);
        expect(find.text('Open'), findsOneWidget);
        expect(find.text('Copy link'), findsOneWidget);
        expect(find.text('Select all', findRichText: true), findsNothing);
        await tester.tap(find.text('Copy link'));
        await tester.pumpAndSettle();
        expect(copies.last, url);
        expect(launcher.launched.length, previousOpens);
        await rightClick(point);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(launcher.launched, hasLength(previousOpens + 1));
        expect(launcher.launched.last, url);
      }
      expect(parentMenus, 0);
      final prose = _labelCenter('Read');
      await mouse.moveTo(prose);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('https://$report'), findsNothing);
      await rightClick(prose);
      expect(find.text('Copy link'), findsNothing);
      await mouse.removePointer();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
  testWidgets(
    'the open menu keeps its URL when streaming removes its citation',
    (tester) async {
      const provisional = 'Temporary source [cite:report].';
      const url = 'https://reports.example.org/analysis?q=2#details';
      final source = ValueNotifier<String?>(provisional);
      final previous = UrlLauncherPlatform.instance, launcher = _Launcher();
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = previous);
      addTearDown(source.dispose);
      await tester.pumpWidget(
        host(
          ValueListenableBuilder<String?>(
            valueListenable: source,
            builder: (_, value, _) => value == null
                ? const SizedBox.shrink()
                : MarkdownWithCodeHighlight(
                    text: value,
                    streaming: true,
                    citationIndexResolver: (_) => '2',
                    citationUrlResolver: (_) => url,
                  ),
          ),
        ),
      );
      for (final replacement in ['Final answer.', null]) {
        source.value = provisional;
        await tester.pumpAndSettle();
        await tester.tapAt(
          tester.getCenter(find.text('2')),
          kind: PointerDeviceKind.mouse,
          buttons: kSecondaryMouseButton,
        );
        await tester.pumpAndSettle();
        expect(find.text('Open'), findsOneWidget);
        source.value = replacement;
        await tester.pumpAndSettle();
        expect(find.text('2', skipOffstage: false), findsNothing);
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }
      expect(launcher.launched, [url, url]);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  test('local image syntax accepts every incomplete escaped-label prefix', () {
    final parser = MarkdownParser(
      inlineSyntaxes: const [LocalImagePathSyntax()],
    );
    const source =
        r'![an escaped \] label\\](/tmp/a picture.png "image title")';
    for (var end = 0; end <= source.length; end++) {
      expect(
        () => parser.parse(source.substring(0, end)),
        returnsNormally,
        reason: 'streaming prefix ending at $end',
      );
    }
    final images = parser
        .parse(source)
        .children
        .single
        .children
        .whereType<ImageNode>();
    expect(images.single.destination, '/tmp/a picture.png');
  });

  testWidgets(
    'an escaped image label can stream through a trailing backslash',
    (tester) async {
      for (final source in [
        r'![label\',
        r'![label\] still open',
        r'![label\] still open](/tmp/a picture.png)',
      ]) {
        await tester.pumpWidget(
          host(MarkdownWithCodeHighlight(text: source, streaming: true)),
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('external links open their URL from a cached paragraph', (
    tester,
  ) async {
    final previous = UrlLauncherPlatform.instance, launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    await tester.pumpWidget(
      host(
        const MarkdownWithCodeHighlight(
          text: '[external](https://example.com/path?a=1)',
          streaming: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(UrlLauncherPlatform.instance, same(launcher));
    await tester.tapAt(_labelCenter('external'));
    await tester.pumpAndSettle();
    expect(launcher.launched, ['https://example.com/path?a=1']);
  });
  testWidgets('only the bare URL opens when Chinese prose follows it', (
    tester,
  ) async {
    final previous = UrlLauncherPlatform.instance, launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    const url = 'https://example.com/document_parsing';
    await tester.pumpWidget(
      host(const MarkdownWithCodeHighlight(text: '请读取 $url只告诉我用途。')),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(_labelCenter('只告诉我'));
    await tester.pumpAndSettle();
    expect(launcher.launched, isEmpty);
    await tester.tapAt(_labelCenter('document_parsing'));
    await tester.pumpAndSettle();
    expect(launcher.launched, [url]);
  });
  testWidgets('workspace links stay inside Kelivo in text and table cells', (
    tester,
  ) async {
    final previous = UrlLauncherPlatform.instance, launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    const link = '[daily_sign.py](kelivo://workspace/shenyu/daily_sign.py)';
    for (final source in [link, '| File |\n| --- |\n| $link |']) {
      await tester.pumpWidget(
        host(
          MarkdownWithCodeHighlight(
            text: source,
            conversationId: 'unavailable-conversation',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(_labelCenter('daily_sign.py'));
      await tester.pump();
      expect(find.text('File not available'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(launcher.launched, isEmpty);
      expect(tester.takeException(), isNull);
    }
  });
}
