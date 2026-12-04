import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  group('Flexx comment handling', () {
    test('ignores single-line comments', () {
      final tokens = Lexer('let x = 10; // comment').scanTokens();

      expect(tokens.map((token) => token.type), [
        TokenType.let,
        TokenType.identifier,
        TokenType.assign,
        TokenType.number,
        TokenType.semicolon,
        TokenType.eof,
      ]);
    });

    test('ignores multiline comments', () {
      final tokens = Lexer('let /* comment */ x = 10;').scanTokens();

      expect(tokens.map((token) => token.type), [
        TokenType.let,
        TokenType.identifier,
        TokenType.assign,
        TokenType.number,
        TokenType.semicolon,
        TokenType.eof,
      ]);
    });

    test('preserves division operators', () {
      final tokens = Lexer('20 / 4').scanTokens();

      expect(tokens[1].type, TokenType.divide);
    });

    test('supports comments at end of file', () {
      final tokens = Lexer('// comment').scanTokens();

      expect(tokens.length, 1);
      expect(tokens.single.type, TokenType.eof);
    });

    test('supports empty block comments', () {
      final tokens = Lexer('/**/').scanTokens();

      expect(tokens.single.type, TokenType.eof);
    });

    test('rejects unterminated block comments', () {
      expect(
        () => Lexer('/* unfinished').scanTokens(),
        throwsA(isA<FormatException>()),
      );
    });

    test('preserves comment markers inside strings', () {
      final tokens = Lexer('"// text /* text */"').scanTokens();

      expect(tokens.first.type, TokenType.string);
      expect(tokens.first.literal, '// text /* text */');
    });

    test('tracks positions after single-line comments', () {
      final tokens = Lexer('// comment\nlet x = 10;').scanTokens();

      expect(tokens.first.line, 2);
      expect(tokens.first.column, 1);
    });

    test('tracks positions after multiline comments', () {
      final tokens = Lexer('/* first\nsecond */\n  let x = 10;').scanTokens();

      expect(tokens.first.line, 3);
      expect(tokens.first.column, 3);
    });

    test('tracks the beginning of multiline strings', () {
      final tokens = Lexer('  "first\nsecond"').scanTokens();

      expect(tokens.first.line, 1);
      expect(tokens.first.column, 3);
    });

    test('tracks tokens following multiline strings', () {
      final tokens = Lexer('"first\nsecond";').scanTokens();

      expect(tokens[1].type, TokenType.semicolon);
      expect(tokens[1].line, 2);
      expect(tokens[1].column, 8);
    });

    test('tracks multi-character operators', () {
      final tokens = Lexer('  >= && !=').scanTokens();

      expect(tokens[0].column, 3);
      expect(tokens[1].column, 6);
      expect(tokens[2].column, 9);
    });

    test('reports unexpected character at correct position', () {
      expect(
        () => Lexer('  @').scanTokens(),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('line 1, column 3'),
          ),
        ),
      );
    });

    test('executes programs containing comments', () {
      const source = '''
Flexx {
  // Declare the initial value.
  let value = 20;

  /*
    Divide the value
    by four.
  */

  print value / 4;
}
''';

      final tokens = Lexer(source).scanTokens();
      final program = Parser(tokens).parse();
      final bytecode = Compiler().compile(program);

      final output = <Object?>[];

      VirtualMachine(onPrint: output.add).run(bytecode);

      expect(output, [5.0]);
    });
  });
}
