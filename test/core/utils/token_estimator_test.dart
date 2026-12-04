import 'dart:convert';

import 'package:Kelivo/core/providers/settings_provider.dart' show ProviderKind;
import 'package:Kelivo/core/utils/token_estimator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('estimateTokens', () {
    test('empty string is 0 tokens', () {
      expect(estimateTokens(''), 0);
    });

    test('counts four UTF-8 bytes per token across script boundaries', () {
      expect(estimateTokens('abcd'), 1);
      expect(estimateTokens('abcde'), 2);
      expect(estimateTokens('你好hello'), 3);
      expect(
        estimateTokens(
          '请检查ContextUsageService里的estimateFinalAssistantTokens，看看RequestHistoryContext会不会重复统计。',
        ),
        29,
      );
      expect(estimateTokens('中' * 400), 300);
      expect(estimateTokens('${'中' * 200}${'a' * 400}'), 250);
    });

    test('matches UTF-8 for supplementary, combining and unpaired scalars', () {
      for (final text in [
        'hello\n  world',
        'é🐈中\u0301',
        '👩🏽‍💻',
        String.fromCharCodes([0xd800, 0x61, 0xdc00]),
      ]) {
        expect(estimateTokens(text), (utf8.encode(text).length + 3) ~/ 4);
      }
    });
  });

  test(
    'streamed segments match a single count even across split surrogates',
    () {
      const text = 'a你好👩🏽‍💻x\uD800';
      final count = TokenTextSize();
      for (var i = 0; i < text.length; i++) {
        count.add(text.substring(i, i + 1));
        count.add('');
      }
      expect(count.bytes, utf8.encode(text).length);
      expect(count.tokens, estimateTokens(text));
    },
  );

  group('estimateImageTokens', () {
    test('unknown or non-positive dimensions are 1000', () {
      for (final kind in ProviderKind.values) {
        expect(estimateImageTokens(kind), 1000);
        expect(estimateImageTokens(kind, width: 1024), 1000);
        expect(estimateImageTokens(kind, height: 1024), 1000);
        expect(estimateImageTokens(kind, width: 0, height: 1024), 1000);
        expect(estimateImageTokens(kind, width: 1024, height: -1), 1000);
      }
    });

    test('OpenAI high-detail tiles', () {
      expect(
        estimateImageTokens(ProviderKind.openai, width: 1024, height: 1024),
        765,
      );
      expect(
        estimateImageTokens(ProviderKind.openai, width: 2048, height: 4096),
        1105,
      );
      expect(
        estimateImageTokens(ProviderKind.openai, width: 512, height: 512),
        255,
      );
    });

    test('Claude area / 750 with 1568 long-edge and 1600 cap', () {
      expect(
        estimateImageTokens(ProviderKind.claude, width: 1000, height: 1000),
        1333,
      );
      expect(
        estimateImageTokens(ProviderKind.claude, width: 2000, height: 2000),
        1600,
      );
    });

    test('Gemini 258-token tiles', () {
      expect(
        estimateImageTokens(ProviderKind.google, width: 300, height: 300),
        258,
      );
      expect(
        estimateImageTokens(ProviderKind.google, width: 384, height: 384),
        258,
      );
      expect(
        estimateImageTokens(ProviderKind.google, width: 960, height: 540),
        1548,
      );
    });
  });

  group('estimateToolsTokens', () {
    const tool = <String, dynamic>{
      'type': 'function',
      'function': {
        'name': 'search',
        'description': 'Search the web',
        'parameters': {
          'type': 'object',
          'properties': {
            'query': {'type': 'string'},
          },
        },
      },
    };

    test('empty list is 0', () {
      expect(estimateToolsTokens(const []), 0);
    });

    test('grows with tool count and adds per-tool overhead', () {
      final one = estimateToolsTokens([tool]);
      final two = estimateToolsTokens([
        tool,
        {...tool},
      ]);
      expect(one, greaterThan(0));
      expect(two, greaterThan(one));
      expect(
        one,
        estimateTokens(jsonEncode([tool])) + kToolDefinitionOverheadTokens,
      );
      expect(
        two,
        estimateTokens(
              jsonEncode([
                tool,
                {...tool},
              ]),
            ) +
            2 * kToolDefinitionOverheadTokens,
      );
    });
  });
}
