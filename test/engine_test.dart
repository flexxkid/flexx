import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  group('Flexx engine', () {
    test('compiles source into bytecode', () {
      final bytecode = engine.compile('Flexx { print 10; }');

      expect(bytecode.instructions, isNotEmpty);
      expect(bytecode.instructions.last.opcode, OpCode.halt);
    });

    test('executes source code', () {
      final output = <Object?>[];

      engine.run('Flexx { print 10 + 20; }', onPrint: output.add);

      expect(output, [30.0]);
    });

    test('executes previously compiled bytecode', () {
      final output = <Object?>[];

      final bytecode = engine.compile('Flexx { print 5 * 5; }');

      engine.execute(bytecode, onPrint: output.add);

      expect(output, [25.0]);
    });

    test('checks valid source', () {
      expect(() => engine.check('Flexx { print 10; }'), returnsNormally);
    });

    test('checks source without executing runtime operations', () {
      expect(
        () => engine.check('Flexx { print undefinedVariable; }'),
        returnsNormally,
      );
    });

    test('generates bytecode inspection output', () {
      final result = engine.inspect('Flexx { print 10; }');

      expect(result, isNotEmpty);
    });
  });

  group('Structured diagnostics', () {
    test('provides lexical error information', () {
      expect(
        () => engine.compile('Flexx { @ }'),
        throwsA(
          isA<FlexxDiagnostic>()
              .having((error) => error.code, 'code', 'FLX1001')
              .having((error) => error.stage, 'stage', DiagnosticStage.lexer)
              .having((error) => error.column, 'column', 9),
        ),
      );
    });

    test('provides parser error information', () {
      expect(
        () => engine.compile('Flexx { let x = ; }'),
        throwsA(
          isA<FlexxDiagnostic>()
              .having((error) => error.code, 'code', 'FLX2001')
              .having((error) => error.stage, 'stage', DiagnosticStage.parser),
        ),
      );
    });

    test('serializes diagnostics', () {
      final error = FlexxDiagnostic(
        code: 'FLX2001',
        stage: DiagnosticStage.parser,
        description: 'Expected expression.',
        line: 2,
        column: 5,
      );

      final json = error.toJson();

      expect(json['code'], 'FLX2001');
      expect(json['stage'], 'parser');
      expect(json['line'], 2);
      expect(json['column'], 5);
    });

    test('renders source excerpts', () {
      final error = FlexxDiagnostic(
        code: 'FLX2001',
        stage: DiagnosticStage.parser,
        description: 'Expected expression.',
        line: 2,
        column: 11,
      );

      final result = DiagnosticRenderer.render(
        error,
        source: 'Flexx {\n  let x = ;\n}',
        filename: 'main.flexx',
      );

      expect(result, contains('FLX2001'));
      expect(result, contains('main.flexx:2:11'));
      expect(result, contains('let x = ;'));
      expect(result, contains('^'));
    });

    test('reports unterminated block comments', () {
      expect(
        () => Lexer('/* unfinished').scanTokens(),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX1002',
          ),
        ),
      );
    });

    test('reports unterminated strings', () {
      expect(
        () => Lexer('"unfinished').scanTokens(),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX1003',
          ),
        ),
      );
    });
  });
}
