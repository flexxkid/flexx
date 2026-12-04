import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> execute(String body) {
    final output = <Object?>[];

    engine.run('Flexx { $body }', onPrint: output.add);

    return output;
  }

  group('Functions', () {
    test('declares and invokes functions', () {
      expect(execute('fn answer() { return 42; } print answer();'), [42.0]);
    });

    test('supports multiple parameters', () {
      expect(execute('fn add(a, b) { return a + b; } print add(5, 7);'), [
        12.0,
      ]);
    });

    test('supports implicit null return', () {
      expect(execute('fn empty() {} print empty();'), [null]);
    });

    test('supports explicit empty return', () {
      expect(execute('fn empty() { return; } print empty();'), [null]);
    });

    test('supports recursion', () {
      expect(
        execute('''
          fn factorial(n) {
            if (n <= 1) {
              return 1;
            }

            return n * factorial(n - 1);
          }

          print factorial(5);
        '''),
        [120.0],
      );
    });

    test('preserves caller stack during nested calls', () {
      expect(
        execute('''
          fn doubleValue(x) {
            return x * 2;
          }

          print 10 + doubleValue(doubleValue(3));
        '''),
        [22.0],
      );
    });

    test('isolates function local variables', () {
      expect(
        execute('''
          let x = 10;

          fn calculate() {
            let x = 20;
            return x;
          }

          print calculate();
          print x;
        '''),
        [20.0, 10.0],
      );
    });

    test('returns from nested scopes', () {
      expect(
        execute('''
          fn value() {
            if (true) {
              return 100;
            }

            return 0;
          }

          print value();
        '''),
        [100.0],
      );
    });

    test('supports closures', () {
      expect(
        execute('''
          fn createCounter(start) {
            let count = start;

            fn increment() {
              count = count + 1;
              return count;
            }

            return increment;
          }

          let a = createCounter(0);
          let b = createCounter(100);

          print a();
          print a();
          print b();
          print a();
        '''),
        [1.0, 2.0, 101.0, 3.0],
      );
    });

    test('supports functions as arguments', () {
      expect(
        execute('''
          fn square(x) {
            return x * x;
          }

          fn apply(operation, value) {
            return operation(value);
          }

          print apply(square, 5);
        '''),
        [25.0],
      );
    });

    test('rejects incorrect argument counts', () {
      expect(() => execute('fn f(x) { return x; } f();'), throwsStateError);
    });

    test('rejects non-callable values', () {
      expect(() => execute('let x = 10; x();'), throwsStateError);
    });

    test('rejects duplicate parameters', () {
      expect(() => execute('fn f(x, x) {}'), throwsA(isA<FlexxDiagnostic>()));
    });

    test('rejects return outside functions', () {
      expect(() => execute('return 10;'), throwsA(isA<FlexxDiagnostic>()));
    });

    test('limits excessive recursion', () {
      final bytecode = engine.compile('Flexx { fn f() { return f(); } f(); }');

      expect(
        () => VirtualMachine(maxCallDepth: 10).run(bytecode),
        throwsStateError,
      );
    });
  });

  group('Constants and scopes', () {
    test('supports immutable constants', () {
      expect(execute('const x = 10; print x;'), [10.0]);
    });

    test('rejects constant reassignment', () {
      expect(() => execute('const x = 10; x = 20;'), throwsStateError);
    });

    test('rejects constant redeclaration', () {
      expect(() => execute('const x = 10; let x = 20;'), throwsStateError);
    });

    test('protects PI', () {
      expect(() => execute('PI = 10;'), throwsStateError);
    });

    test('supports standalone lexical blocks', () {
      expect(
        execute('''
          let x = 10;
          {
            const x = 20;
            print x;
          }
          print x;
        '''),
        [20.0, 10.0],
      );
    });
  });

  group('Runtime library', () {
    test('supports null literals', () {
      expect(execute('print null;'), [null]);
    });

    test('converts strings into numbers', () {
      expect(execute('print number("12.5") + 2.5;'), [15.0]);
    });

    test('converts numbers into strings', () {
      expect(execute('print string(10);'), ['10.0']);
    });

    test('converts strings into booleans', () {
      expect(execute('print boolean("false");'), [false]);
    });

    test('identifies runtime types', () {
      expect(
        execute('''
          print type(10);
          print type("text");
          print type(true);
          print type(null);
        '''),
        ['number', 'string', 'boolean', 'null'],
      );
    });

    test('rejects invalid numeric conversion', () {
      expect(() => execute('number("invalid");'), throwsStateError);
    });

    test('supports injected interactive input', () {
      final output = <Object?>[];
      final prompts = <String>[];

      engine.run(
        'Flexx { print number(input("Value: ")) * 2; }',
        onInput: (prompt) {
          prompts.add(prompt);
          return '21';
        },
        onPrint: output.add,
      );

      expect(prompts, ['Value: ']);
      expect(output, [42.0]);
    });

    test('supports string escape sequences', () {
      expect(execute(r'print "A\nB\tC\"D\\E";'), ['A\nB\tC"D\\E']);
    });

    test('rejects unknown escape sequences', () {
      expect(() => execute(r'print "\q";'), throwsA(isA<FlexxDiagnostic>()));
    });

    test('validates unary positive operands', () {
      expect(() => execute('print +"text";'), throwsException);
    });
  });

  group('Function bytecode artifacts', () {
    test('serializes and executes functions', () {
      final output = <Object?>[];

      final artifact = engine.build('''
        Flexx {
          fn square(x) {
            return x * x;
          }

          print square(9);
        }
      ''');

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [81.0]);
    });

    test('serializes nested functions and closures', () {
      final output = <Object?>[];

      final artifact = engine.build('''
        Flexx {
          fn outer(x) {
            fn inner(y) {
              return x + y;
            }

            return inner;
          }

          let addTen = outer(10);
          print addTen(5);
        }
      ''');

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [15.0]);
    });

    test('loads version one artifacts', () {
      const artifact = '''
      {
        "magic": "FLEXX_BYTECODE",
        "version": 1,
        "constants": [42.0],
        "instructions": [
          {"opcode": "constant", "operand": 0},
          {"opcode": "print", "operand": null},
          {"opcode": "halt", "operand": null}
        ]
      }
      ''';

      final output = <Object?>[];

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [42.0]);
    });

    test('inspects nested function instructions', () {
      final result = engine.inspect(
        'Flexx { fn answer() { return 42; } print answer(); }',
      );

      expect(result, contains('FUNCTION: answer'));
      expect(result, contains('RETURN_VALUE'));
    });
  });
}
