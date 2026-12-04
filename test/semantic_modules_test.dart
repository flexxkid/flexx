import 'dart:io';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  group('Semantic analysis', () {
    test('accepts valid declarations', () {
      expect(
        () => engine.check('Flexx { let x = 10; print x; }', strict: true),
        returnsNormally,
      );
    });

    test('rejects undefined identifiers', () {
      expect(
        () => engine.check('Flexx { print missing; }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4001',
          ),
        ),
      );
    });

    test('rejects assignment to constants', () {
      expect(
        () => engine.check('Flexx { const x = 10; x = 20; }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4002',
          ),
        ),
      );
    });

    test('rejects constant postfix mutation', () {
      expect(
        () => engine.check('Flexx { const x = 10; x++; }', strict: true),
        throwsA(isA<FlexxDiagnostic>()),
      );
    });

    test('rejects incorrect function arity', () {
      expect(
        () =>
            engine.check('Flexx { fn f(x) { return x; } f(); }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4004',
          ),
        ),
      );
    });

    test('supports recursive declarations', () {
      expect(
        () => engine.check('''
          Flexx {
            fn factorial(n) {
              if (n <= 1) {
                return 1;
              }
              return n * factorial(n - 1);
            }

            print factorial(5);
          }
          ''', strict: true),
        returnsNormally,
      );
    });

    test('supports advanced loop scopes', () {
      expect(
        () => engine.check('''
          Flexx {
            let total = 0;

            for (let item in [1, 2, 3]) {
              total += item;
            }

            print total;
          }
          ''', strict: true),
        returnsNormally,
      );
    });

    test('supports standard library symbols', () {
      expect(
        () => engine.check(
          'Flexx { print sqrt(25); print sum([1, 2]); }',
          strict: true,
        ),
        returnsNormally,
      );
    });

    test('preserves permissive engine compatibility', () {
      expect(() => engine.check('Flexx { print missing; }'), returnsNormally);
    });
  });

  group('Module system', () {
    late Directory workspace;
    late String filename;

    setUp(() {
      workspace = Directory.systemTemp.createTempSync('flexx-modules-');

      filename = '${workspace.path}/main.flexx';

      File('${workspace.path}/math.flexx').writeAsStringSync('''
        Flexx {

          const multiplier = 2;

          export fn doubleValue(x) {
            return x * multiplier;
          }

          export const version = "1.0";
        }
        ''');
    });

    tearDown(() {
      if (workspace.existsSync()) {
        workspace.deleteSync(recursive: true);
      }
    });

    test('imports and invokes exported functions', () {
      final output = <Object?>[];

      engine.run(
        '''
        Flexx {
          import "math.flexx" as math;
          print math.doubleValue(21);
        }
        ''',
        filename: filename,
        strict: true,
        onPrint: output.add,
      );

      expect(output, [42.0]);
    });

    test('imports exported constants', () {
      final output = <Object?>[];

      engine.run(
        '''
        Flexx {
          import "math.flexx" as math;
          print math.version;
        }
        ''',
        filename: filename,
        strict: true,
        onPrint: output.add,
      );

      expect(output, ['1.0']);
    });

    test('preserves module-private closure variables', () {
      final output = <Object?>[];

      engine.run(
        '''
        Flexx {
          import "math.flexx" as math;
          let multiplier = 100;
          print math.doubleValue(5);
        }
        ''',
        filename: filename,
        onPrint: output.add,
      );

      expect(output, [10.0]);
    });

    test('rejects missing modules', () {
      expect(
        () => engine.check(
          '''
          Flexx {
            import "unknown.flexx" as unknown;
          }
          ''',
          filename: filename,
          strict: true,
        ),
        throwsA(isA<FlexxDiagnostic>()),
      );
    });

    test('supports nested module dependencies', () {
      File('${workspace.path}/outer.flexx').writeAsStringSync('''
        Flexx {
          import "math.flexx" as math;

          export fn calculate(x) {
            return math.doubleValue(x) + 1;
          }
        }
        ''');

      final output = <Object?>[];

      engine.run(
        '''
        Flexx {
          import "outer.flexx" as outer;
          print outer.calculate(10);
        }
        ''',
        filename: filename,
        strict: true,
        onPrint: output.add,
      );

      expect(output, [21.0]);
    });

    test('rejects circular imports', () {
      File('${workspace.path}/a.flexx')
          .writeAsStringSync('Flexx { import "b.flexx" as b; }');

      File('${workspace.path}/b.flexx')
          .writeAsStringSync('Flexx { import "a.flexx" as a; }');

      expect(
        () => engine.check(
          'Flexx { import "a.flexx" as a; }',
          filename: filename,
        ),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.description,
            'description',
            contains('Circular module'),
          ),
        ),
      );
    });

    test('bundles module bytecode without source dependency', () {
      final artifact = engine.build(
        '''
        Flexx {
          import "math.flexx" as math;
          print math.doubleValue(50);
        }
        ''',
        filename: filename,
        strict: true,
      );

      File('${workspace.path}/math.flexx').deleteSync();

      final output = <Object?>[];

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [100.0]);
    });

    test('does not expose unexported declarations', () {
      expect(
        () => engine.run('''
          Flexx {
            import "math.flexx" as math;
            print math.multiplier;
          }
          ''', filename: filename),
        throwsStateError,
      );
    });

    test('reuses imported module initialization', () {
      File('${workspace.path}/counter.flexx').writeAsStringSync('''
        Flexx {

          let count = 0;

          export fn next() {
            count++;
            return count;
          }
        }
        ''');

      final output = <Object?>[];

      engine.run(
        '''
        Flexx {
          import "counter.flexx" as first;
          import "counter.flexx" as second;

          print first.next();
          print second.next();
        }
        ''',
        filename: filename,
        onPrint: output.add,
      );

      expect(output, [1.0, 2.0]);
    });
  });
}
