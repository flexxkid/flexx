import 'package:flutter_test/flutter_test.dart';

import 'package:flexx_studio/features/editor/completion_engine.dart';
import 'package:flexx_studio/features/editor/document_search.dart';

void main() {
  group('Autocomplete', () {
    test('extracts current identifier prefix', () {
      expect(CompletionEngine.prefix('print sq', 8), 'sq');
    });

    test('suggests standard library functions', () {
      final result = CompletionEngine.suggestions('print sq', 8);

      expect(result.map((item) => item.name), contains('sqrt'));
    });

    test('suggests user declarations', () {
      const source = '''
Flexx {
  let total = 100;
  print tot''';

      final result = CompletionEngine.suggestions(source, source.length);

      expect(result.map((item) => item.name), contains('total'));
    });

    test('recognizes declared functions', () {
      const source = 'fn calculate(x) {} cal';

      final result = CompletionEngine.suggestions(source, source.length);

      expect(
        result.any((item) {
          return item.name == 'calculate' &&
              item.kind == CompletionKind.function;
        }),
        isTrue,
      );
    });

    test('ignores declarations inside comments', () {
      const source = '// let hidden = 1\nhid';

      final result = CompletionEngine.suggestions(source, source.length);

      expect(result.map((item) => item.name), isNot(contains('hidden')));
    });
  });

  group('Document search', () {
    test('finds all occurrences', () {
      expect(DocumentSearch.matches('Flexx Flexx Flexx', 'Flexx'), [0, 6, 12]);
    });

    test('supports case insensitive searching', () {
      expect(DocumentSearch.matches('Flexx flexx FLEXX', 'flexx').length, 3);
    });

    test('supports case sensitive searching', () {
      expect(
        DocumentSearch.matches(
          'Flexx flexx FLEXX',
          'Flexx',
          caseSensitive: true,
        ),
        [0],
      );
    });

    test('wraps search to document beginning', () {
      expect(DocumentSearch.next('Flexx source', 'Flexx', 12), 0);
    });

    test('replaces all matching text', () {
      expect(
        DocumentSearch.replaceAll('hello hello', 'hello', 'Flexx'),
        'Flexx Flexx',
      );
    });

    test('treats search as literal text', () {
      expect(DocumentSearch.matches('a.b axb', 'a.b'), [0]);
    });

    test('calculates line offsets', () {
      expect(DocumentSearch.lineOffset('first\nsecond\nthird', 3), 13);
    });

    test('ignores empty search terms', () {
      expect(DocumentSearch.matches('Flexx', ''), isEmpty);
    });
  });
}
