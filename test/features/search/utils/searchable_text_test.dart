import 'package:flutter_test/flutter_test.dart';

import 'package:Kelivo/features/search/utils/searchable_text.dart';

void main() {
  test('index text separates unsegmented scripts and keeps words whole', () {
    expect(searchIndexText('Flutter动画 tips'), 'Flutter 动  画  tips');
    expect(searchIndexText('plain words'), 'plain words');
    expect(searchIndexText('𠀀한ひ'), ' 𠀀  한  ひ ');
  });

  test('index text drops hidden reasoning and generated interface source', () {
    final text = searchIndexText(
      'before <think>secret</think> middle\n'
      '```kelivo-ui\nroot = Card("dsl")\n```\nafter\n'
      '```dart\nvisible();\n```',
    );
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('dsl')));
    expect(text, contains('before'));
    expect(text, contains('middle'));
    expect(text, contains('after'));
    expect(text, contains('visible();'));
  });

  test('an unterminated interface fence hides the rest of the message', () {
    expect(
      searchIndexText('shown\n```kelivo-ui\nhidden'),
      isNot(contains('hidden')),
    );
  });

  test('a longer closing fence ends the interface source', () {
    final text = searchIndexText('```kelivo-ui\nhidden\n````\nafter');
    expect(text, isNot(contains('hidden')));
    expect(text, contains('after'));
    expect(
      searchIndexText('````kelivo-ui\nhidden\n```\nstill hidden'),
      isNot(contains('still')),
    );
  });

  test('a web card keeps its title and summary but not its document', () {
    final text = searchIndexText(
      'before\n```kelivo-web\n'
      '{"version":1,"title":"WebOrbit","summary":"Planet paths"}\n'
      '<html>markup</html>\n```\nafter',
    );
    expect(text, contains('WebOrbit'));
    expect(text, contains('Planet paths'));
    expect(text, isNot(contains('markup')));
    expect(text, isNot(contains('version')));
    expect(text, contains('after'));
    expect(
      searchIndexText('```kelivo-web\nnot json\n```\nafter').trim(),
      'after',
    );
  });

  test('query tokens are lower-cased and unique', () {
    expect(searchTokens('  Foo  bar FOO '), ['foo', 'bar']);
    expect(searchTokens('   '), isEmpty);
  });

  test('match expressions are phrases with a prefix for trailing words', () {
    expect(searchMatchExpression('flut'), '"flut" *');
    expect(searchMatchExpression('flut', prefix: false), '"flut"');
    expect(searchMatchExpression('天气'), '" 天  气 "');
    expect(searchMatchExpression('flutter动画'), '"flutter 动  画 "');
    expect(searchMatchExpression('动画v2'), '" 动  画 v2" *');
    expect(searchMatchExpression('say"hi'), '"say""hi" *');
    expect(searchMatchExpression('c++'), '"c++"');
    expect(searchMatchExpression('++'), isNull);
  });

  test('snippet centres the first match and marks clipped ends', () {
    final long = '${'filler ' * 60}needle ${'tail ' * 60}';
    final snippet = searchSnippet(long, ['needle']);
    expect(snippet, startsWith('…'));
    expect(snippet, endsWith('…'));
    expect(snippet, contains('needle'));
    expect(snippet.length, lessThanOrEqualTo(162));
    expect(snippet.indexOf('needle'), lessThan(80));
  });

  test('snippet collapses whitespace and matches case-insensitively', () {
    expect(
      searchSnippet('Line one\n\n  The  NEEDLE here', ['needle']),
      'Line one The NEEDLE here',
    );
    expect(searchSnippet('short text', ['absent']), 'short text');
    expect(searchSnippet('<think>needle</think>shown', ['needle']), 'shown');
  });

  test('snippet never splits a surrogate pair', () {
    final text = '${'😀' * 200}needle${'😀' * 200}';
    final snippet = searchSnippet(text, ['needle']);
    expect(snippet, contains('needle'));
    expect(() => snippet.runes.toList(), returnsNormally);
    expect(
      snippet.runes.every((rune) => rune < 0xd800 || rune > 0xdfff),
      isTrue,
    );
  });
}
