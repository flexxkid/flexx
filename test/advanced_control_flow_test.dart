import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> run(String body) {
    final output = <Object?>[];

    engine.run('Flexx { $body }', onPrint: output.add);

    return output;
  }

  test('supports else-if branches', () {
    expect(
      run('''
        let x = 2;
        if (x == 1) {
          print "first";
        } else if (x == 2) {
          print "second";
        } else {
          print "third";
        }
      '''),
      ['second'],
    );
  });

  test('supports traditional for loops', () {
    expect(run('for (let i = 0; i < 3; i++) { print i; }'), [0.0, 1.0, 2.0]);
  });

  test('iterates over collections', () {
    expect(run('for (let item in [10, 20, 30]) { print item; }'), [
      10.0,
      20.0,
      30.0,
    ]);
  });

  test('supports compound addition', () {
    expect(run('let x = 10; x += 5; print x;'), [15.0]);
  });

  test('supports compound subtraction', () {
    expect(run('let x = 10; x -= 5; print x;'), [5.0]);
  });

  test('supports compound multiplication', () {
    expect(run('let x = 10; x *= 5; print x;'), [50.0]);
  });

  test('supports compound division', () {
    expect(run('let x = 10; x /= 5; print x;'), [2.0]);
  });

  test('supports compound modulo', () {
    expect(run('let x = 10; x %= 3; print x;'), [1.0]);
  });

  test('postfix increment preserves original value', () {
    expect(run('let x = 5; print x++; print x;'), [5.0, 6.0]);
  });

  test('postfix decrement preserves original value', () {
    expect(run('let x = 5; print x--; print x;'), [5.0, 4.0]);
  });

  test('supports conditional expressions', () {
    expect(run('print true ? 10 : 20;'), [10.0]);
  });

  test('conditional expressions short circuit', () {
    expect(run('print false ? missing : 20;'), [20.0]);
  });

  test('break exits while loops', () {
    expect(
      run('''
        let i = 0;
        while (true) {
          if (i == 3) {
            break;
          }
          print i;
          i++;
        }
      '''),
      [0.0, 1.0, 2.0],
    );
  });

  test('continue executes for increment', () {
    expect(
      run('''
        for (let i = 0; i < 5; i++) {
          if (i == 2) {
            continue;
          }
          print i;
        }
      '''),
      [0.0, 1.0, 3.0, 4.0],
    );
  });

  test('break restores nested scopes', () {
    expect(
      run('''
        let value = 10;

        while (true) {
          let value = 20;

          if (true) {
            let value = 30;
            break;
          }
        }

        print value;
      '''),
      [10.0],
    );
  });

  test('break affects only the innermost loop', () {
    expect(
      run('''
        for (let i = 0; i < 2; i++) {
          for (let j = 0; j < 5; j++) {
            if (j == 2) {
              break;
            }
            print j;
          }
        }
      '''),
      [0.0, 1.0, 0.0, 1.0],
    );
  });

  test('for variables remain scoped', () {
    expect(
      run('''
        let i = 100;
        for (let i = 0; i < 2; i++) {
          print i;
        }
        print i;
      '''),
      [0.0, 1.0, 100.0],
    );
  });

  test('rejects break outside loops', () {
    expect(() => run('break;'), throwsA(isA<FlexxDiagnostic>()));
  });

  test('rejects continue outside loops', () {
    expect(() => run('continue;'), throwsA(isA<FlexxDiagnostic>()));
  });

  test('rejects break crossing function boundaries', () {
    expect(
      () => run('''
        while (true) {
          fn invalid() {
            break;
          }
        }
      '''),
      throwsA(isA<FlexxDiagnostic>()),
    );
  });

  test('executes compiled advanced control flow', () {
    final output = <Object?>[];

    final artifact = engine.build('''
      Flexx {
        let total = 0;

        for (let item in [1, 2, 3]) {
          total += item;
        }

        print total;
      }
    ''');

    engine.runArtifact(artifact, onPrint: output.add);

    expect(output, [6.0]);
  });
}
