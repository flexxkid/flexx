import 'package:flexx/flexx.dart';
import 'package:flexx/src/interpreter/interpreter.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  test('identifies compiled functions', () {
    final output = <Object?>[];

    engine.run(
      'Flexx { fn example() {} print type(example); }',
      onPrint: output.add,
    );

    expect(output, ['function']);
  });

  test('identifies native functions', () {
    final output = <Object?>[];

    engine.run(
      'Flexx { print type(input); print type(number); }',
      onPrint: output.add,
    );

    expect(output, ['function', 'function']);
  });

  test('preserves values across recursive calls', () {
    final output = <Object?>[];

    engine.run('''
      Flexx {
        fn factorial(n) {
          if (n <= 1) {
            return 1;
          }

          return n * factorial(n - 1);
        }

        print 10 + factorial(5) + factorial(3);
      }
      ''', onPrint: output.add);

    expect(output, [136.0]);
  });

  test('restores caller environment after return', () {
    final output = <Object?>[];

    engine.run('''
      Flexx {
        let value = 10;

        fn change() {
          let value = 20;

          if (true) {
            let value = 30;
            return value;
          }
        }

        print change();
        print value;
      }
      ''', onPrint: output.add);

    expect(output, [30.0, 10.0]);
  });

  test('interpreter supports functions and recursion', () {
    final environment = Environment();
    final interpreter = Interpreter(environment);

    const source = '''
      Flexx {
        fn factorial(n) {
          if (n <= 1) {
            return 1;
          }

          return n * factorial(n - 1);
        }

        let result = factorial(5);
      }
    ''';

    interpreter.interpret(Parser(Lexer(source).scanTokens()).parse());

    expect(environment.get('result'), 120.0);
  });

  test('interpreter identifies function types', () {
    final environment = Environment();
    final interpreter = Interpreter(environment);

    const source = '''
      Flexx {
        fn example() {}
        let result = type(example);
      }
    ''';

    interpreter.interpret(Parser(Lexer(source).scanTokens()).parse());

    expect(environment.get('result'), 'function');
  });

  test('interpreter protects constants', () {
    final interpreter = Interpreter(Environment());

    const source = '''
      Flexx {
        const value = 10;
        value = 20;
      }
    ''';

    expect(
      () => interpreter.interpret(Parser(Lexer(source).scanTokens()).parse()),
      throwsStateError,
    );
  });

  test('compiled artifacts preserve interactive input', () {
    final output = <Object?>[];

    final artifact = engine.build(
      'Flexx { print number(input("Value: ")) * 2; }',
    );

    engine.runArtifact(artifact, onPrint: output.add, onInput: (_) => '25');

    expect(output, [50.0]);
  });
}
