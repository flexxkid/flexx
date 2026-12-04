import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  late List<Object?> output;
  late ReplSession session;

  setUp(() {
    output = [];

    session = ReplSession(onPrint: output.add);
  });

  group('Persistent REPL execution', () {
    test('executes arithmetic', () {
      session.execute('print 10 + 20;');

      expect(output, [30.0]);
    });

    test('preserves variables between executions', () {
      session.execute('let x = 25;');
      session.execute('print x;');

      expect(output, [25.0]);
    });

    test('preserves variable assignments', () {
      session.execute('let x = 10;');
      session.execute('x += 5;');
      session.execute('print x;');

      expect(output, [15.0]);
    });

    test('preserves functions between executions', () {
      session.execute('fn square(x) { return x * x; }');

      session.execute('print square(8);');

      expect(output, [64.0]);
    });

    test('supports mathematical library operations', () {
      session.execute('let x = [10, 20, 30];');
      session.execute('print mean(x);');

      expect(output, [20.0]);
    });

    test('preserves collections', () {
      session.execute('let x = [1, 2];');
      session.execute('append(x, 3);');
      session.execute('print length(x);');

      expect(output, [3.0]);
    });

    test('preserves constants', () {
      session.execute('const maximum = 100;');

      expect(
        () => session.execute('maximum = 200;'),
        throwsA(isA<StateError>()),
      );
    });

    test('retains session after a compilation error', () {
      session.execute('let x = 10;');

      expect(() => session.execute('let = ;'), throwsA(isA<FormatException>()));

      session.execute('print x;');

      expect(output, [10.0]);
    });

    test('reset clears user declarations', () {
      session.execute('let x = 10;');
      session.reset();

      expect(
        () => session.execute('print x;'),
        throwsA(
          isA<Exception>().having(
            (error) => error.toString(),
            'message',
            contains('Undefined variable "x"'),
          ),
        ),
      );
    });

    test('supports complete Flexx programs', () {
      session.execute('Flexx { print 50; }');

      expect(output, [50.0]);
    });
  });

  group('Multiline input tracking', () {
    test('recognizes complete statements', () {
      expect(InputTracker.isComplete('let x = 10;'), isTrue);
    });

    test('recognizes unfinished functions', () {
      expect(InputTracker.isComplete('fn square(x) {'), isFalse);
    });

    test('recognizes completed functions', () {
      expect(
        InputTracker.isComplete('fn square(x) {\n return x*x;\n}'),
        isTrue,
      );
    });

    test('recognizes unfinished collections', () {
      expect(InputTracker.isComplete('let x = [1, 2,'), isFalse);
    });

    test('ignores brackets inside strings', () {
      expect(InputTracker.isComplete('print "{";'), isTrue);
    });

    test('ignores brackets inside comments', () {
      expect(InputTracker.isComplete('// {\nprint 10;'), isTrue);
    });

    test('recognizes unfinished block comments', () {
      expect(InputTracker.isComplete('/* unfinished'), isFalse);
    });

    test('recognizes unfinished strings', () {
      expect(InputTracker.isComplete('print "hello'), isFalse);
    });
  });
}
