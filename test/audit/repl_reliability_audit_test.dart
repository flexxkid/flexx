import 'package:flexx/src/repl/repl_session.dart';
import 'package:test/test.dart';

void main() {
  late List<Object?> output;
  late ReplSession session;

  setUp(() {
    output = <Object?>[];

    session = ReplSession(onPrint: output.add);
  });

  test('preserves declarations across submissions', () {
    session.execute('let value = 42;');
    session.execute('print value;');

    expect(output, [42.0]);
  });

  test('preserves variable updates', () {
    session.execute('let value = 10;');
    session.execute('value += 20;');
    session.execute('print value;');

    expect(output, [30.0]);
  });

  test('preserves functions across submissions', () {
    session.execute('''
fn twice(value) {
  return value * 2;
}
''');

    session.execute('print twice(21);');

    expect(output, [42.0]);
  });

  test('preserves collection mutations', () {
    session.execute('let values = [10,20];');
    session.execute('values[0] = 42;');
    session.execute('print values[0];');

    expect(output, [42.0]);
  });

  test('preserves constants across submissions', () {
    session.execute('const value = 42;');
    session.execute('print value;');

    expect(output, [42.0]);
  });

  test('rejects constant reassignment', () {
    session.execute('const value = 42;');

    expect(() => session.execute('value = 100;'), throwsA(isA<StateError>()));

    session.execute('print value;');

    expect(output, [42.0]);
  });

  test('recovers after invalid syntax', () {
    session.execute('let value = 42;');

    expect(() => session.execute('print ;'), throwsA(isA<FormatException>()));

    session.execute('print value;');

    expect(output, [42.0]);
  });

  test('recovers after runtime arithmetic errors', () {
    session.execute('let value = 42;');

    expect(
      () => session.execute('print true * 10;'),
      throwsA(isA<Exception>()),
    );

    session.execute('print value;');

    expect(output, [42.0]);
  });

  test('recovers after invalid collection access', () {
    session.execute('let values = [42];');

    expect(
      () => session.execute('print values[100];'),
      throwsA(isA<RangeError>()),
    );

    session.execute('print values[0];');

    expect(output, [42.0]);
  });

  test('supports persistent closure state', () {
    session.execute('''
fn counter() {
  let count = 0;

  fn next() {
    count++;
    return count;
  }

  return next;
}
''');

    session.execute('let next = counter();');

    session.execute('print next();');
    session.execute('print next();');

    expect(output, [1.0, 2.0]);
  });

  test('reset clears previous declarations', () {
    session.execute('let value = 42;');

    session.reset();

    expect(() => session.execute('print value;'), throwsA(isA<Exception>()));
  });

  test('reset preserves built-in functions', () {
    session.reset();

    session.execute('print number("42");');

    expect(output, [42.0]);
  });

  test('ignores empty submissions', () {
    session.execute('');
    session.execute('   ');
    session.execute('\n\n');

    expect(output, isEmpty);
  });

  test('supports complete Flexx programs', () {
    session.execute('Flexx { print 42; }');

    expect(output, [42.0]);
  });

  test('supports independent interactive sessions', () {
    final otherOutput = <Object?>[];

    final other = ReplSession(onPrint: otherOutput.add);

    session.execute('let value = 10;');
    other.execute('let value = 20;');

    session.execute('print value;');
    other.execute('print value;');

    expect(output, [10.0]);
    expect(otherOutput, [20.0]);
  });
  test(
    'reports unsupported module declarations and keeps prior REPL state',
    () {
      final values = <Object?>[];
      final interactive = ReplSession(onPrint: values.add);
      interactive.execute('let FlexxValue = 6;');
      expect(
        () => interactive.execute('import "scores.flexx" as scores;'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('saved Flexx program'),
          ),
        ),
      );
      interactive.execute('print FlexxValue + 1;');
      expect(values, [7.0]);
    },
  );
}
