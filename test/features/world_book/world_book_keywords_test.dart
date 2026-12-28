import 'package:Kelivo/features/world_book/utils/world_book_keywords.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('addWorldBookKeywords', () {
    test(
      'splits only new input on either comma and preserves first-seen order',
      () {
        const existing = ['a,b', '城堡，森林', 'dragon'];
        expect(
          addWorldBookKeywords(
            existing,
            ' knight， dragon,  ,城堡，knight, New York; NY,Dragon，',
            useRegex: false,
          ),
          [...existing, 'knight', '城堡', 'New York; NY', 'Dragon'],
        );
      },
    );

    test('deduplicates existing keywords without splitting stored phrases', () {
      expect(
        addWorldBookKeywords(
          ['dragon', 'dragon', 'a,b'],
          'knight,forest',
          useRegex: false,
        ),
        ['dragon', 'a,b', 'knight', 'forest'],
      );
    });

    test('ignores empty items and submissions with no new keywords', () {
      const existing = ['dragon'];
      for (final input in ['', '  ', ', ，,', ' dragon，dragon, ']) {
        expect(
          addWorldBookKeywords(existing, input, useRegex: false),
          existing,
        );
      }
    });

    test('keeps regex punctuation and escapes in a single trimmed pattern', () {
      const pattern = r'\d{1,3}[,，]name';
      final keywords = addWorldBookKeywords([], ' $pattern ', useRegex: true);
      expect(keywords, [pattern]);
      expect(addWorldBookKeywords(keywords, pattern, useRegex: true), [
        pattern,
      ]);
    });
  });
}
