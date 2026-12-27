import 'package:flutter/services.dart';
import 'package:Kelivo/core/models/assistant.dart';
import 'package:Kelivo/core/models/assistant_regex.dart';
import 'package:Kelivo/utils/assistant_regex.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markstream/markstream_core.dart';
import 'package:Kelivo/core/services/app_control/command.dart';
import 'package:Kelivo/shared/markdown/kelivo_markdown_extensions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('installed manual examples agree with the message renderer', () async {
    final pages = <String, String>{
      for (final topic in manualTopics)
        topic: await rootBundle.loadString(
          'assets/app_control/manual/${topic.replaceAll(" ", "-")}.md',
        ),
    };
    final commands = RegExp(r'`(kelivo provider [^`]+)`')
        .allMatches(pages['provider-routing']!)
        .map((m) => AppCommand.parse({'command': m.group(1)}));
    expect(commands.map((c) => c.spec.action), [
      'show',
      'set',
      'list',
      'add',
      'set',
      'set',
      'fetch',
      'add',
      'set',
    ]);
    expect(commands.last.options, {'model': 'writer', 'key-group': 'Economy'});
    expect(commands.elementAt(7).options['key-group'], 'Economy');
    const parser = MarkdownParser();
    final limits = RegExp(r'`(kelivo settings set subagent [^`]+)`')
        .allMatches(pages['subagent']!)
        .map((m) => AppCommand.parse({'command': m.group(1)}));
    expect(limits.map((c) => c.target), ['subagent', 'subagent']);
    expect(limits.map((c) => c.options), [
      {'concurrency': 3},
      {'max-requests': 40},
    ]);
    final inline = RegExp(
      r'Example: `([^`]+)`',
    ).firstMatch(pages['rendering math']!)!.group(1)!;
    expect(
      parser
          .parse(inline)
          .children
          .single
          .children
          .whereType<MathInlineNode>()
          .single
          .tex,
      'a+b',
    );
    final long = '\$${'x' * 513}\$';
    expect(
      parser.parse(long).children.single.children.whereType<MathInlineNode>(),
      isEmpty,
    );
    final html = RegExp(
      r'Example: `([^`]+)`',
    ).firstMatch(pages['rendering html']!)!.group(1)!;
    expect(toPlainText(parser.parse(html)), 'Enter');
    expect(
      toPlainText(parser.parse('before<script>DROP</script>after')),
      'beforeafter',
    );
    final strike = RegExp(
      r'Example: `([^`]+)`',
    ).firstMatch(pages['rendering']!)!.group(1)!;
    expect(toPlainText(parser.parse(strike)), 'removed');
    expect(
      kelivoMarkdownExtensions.codeBlockBuilders.keys,
      containsAll(['math', 'mermaid', 'svg', 'html', 'plantuml', 'kelivo-ui']),
    );
    final replacements = RegExp(
      r'Example: match `([^`]+)` and replace with `([^`]+)`',
    ).firstMatch(pages['regex']!)!;
    final assistant = Assistant(
      id: 'a',
      name: 'A',
      regexRules: [
        AssistantRegex(
          id: 'r',
          name: 'Status',
          pattern: replacements.group(1)!,
          replacement: replacements.group(2)!,
          scopes: const [AssistantRegexScope.assistant],
          visualOnly: true,
        ),
      ],
    );
    const status = 'STATUS: Ready';
    String transform(AssistantRegexTransformTarget target) =>
        applyAssistantRegexes(
          status,
          assistant: assistant,
          scope: AssistantRegexScope.assistant,
          target: target,
        );
    expect(
      toPlainText(
        parser.parse(transform(AssistantRegexTransformTarget.visual)),
      ),
      'Ready',
    );
    expect(transform(AssistantRegexTransformTarget.send), status);
    final sample = RegExp(
      r'Example: `([^`]+)`',
    ).firstMatch(pages['message-style']!)!.group(1)!;
    expect(AppCommand.parse({'command': sample}).options['radius'], 18);
    final quota = RegExp(
      r'`(kelivo settings set display [^`]+)`',
    ).firstMatch(pages['message-style']!)!.group(1)!;
    expect(
      AppCommand.parse({'command': quota}).options['quota-remaining'],
      true,
    );
    for (final lang in ['mermaid', 'svg', 'plantuml']) {
      final fence = '```$lang\ngraph LR\n```';
      expect((parser.parse(fence).children.single as CodeBlockNode).info, lang);
    }
  });
}
