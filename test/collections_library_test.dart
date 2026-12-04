import 'package:flexx/flexx.dart';
import 'package:flexx/src/interpreter/interpreter.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> run(String body) {
    final output = <Object?>[];

    engine.run('Flexx { $body }', onPrint: output.add);

    return output;
  }

  group('Collections', () {
    test('creates lists', () {
      expect(run('print [1, 2, 3];'), [
        [1.0, 2.0, 3.0],
      ]);
    });

    test('creates empty lists', () {
      expect(run('print [];'), [<Object?>[]]);
    });

    test('creates dictionaries', () {
      expect(run('print {"name": "Flexx", "version": 5};'), [
        {'name': 'Flexx', 'version': 5.0},
      ]);
    });

    test('creates empty dictionaries', () {
      expect(run('let data = {}; print data;'), [<Object?, Object?>{}]);
    });

    test('accesses list elements', () {
      expect(run('let data = [10, 20, 30]; print data[1];'), [20.0]);
    });

    test('updates list elements', () {
      expect(run('let data = [10, 20]; data[0] = 50; print data[0];'), [50.0]);
    });

    test('accesses dictionary entries', () {
      expect(run('let data = {"name": "Flexx"}; print data["name"];'), [
        'Flexx',
      ]);
    });

    test('adds dictionary entries', () {
      expect(run('let data = {}; data["value"] = 10; print data["value"];'), [
        10.0,
      ]);
    });

    test('accesses nested collections', () {
      expect(run('let data = [[1, 2], [3, 4]]; print data[1][0];'), [3.0]);
    });

    test('updates nested collections', () {
      expect(run('let data = [[1, 2]]; data[0][1] = 20; print data[0][1];'), [
        20.0,
      ]);
    });

    test('passes collections to functions', () {
      expect(run('fn first(data) { return data[0]; } print first([5, 6]);'), [
        5.0,
      ]);
    });

    test('returns collections from functions', () {
      expect(run('fn make() { return [7, 8]; } print make()[1];'), [8.0]);
    });

    test('supports indexed assignment expressions', () {
      expect(run('let data = [1]; print data[0] = 9;'), [9.0]);
    });

    test('rejects invalid indexes', () {
      expect(() => run('print [1, 2][10];'), throwsRangeError);
    });

    test('rejects fractional indexes', () {
      expect(() => run('print [1, 2][0.5];'), throwsStateError);
    });

    test('rejects missing dictionary keys', () {
      expect(() => run('print {"a": 1}["b"];'), throwsStateError);
    });

    test('identifies collection types', () {
      expect(run('print type([]); print type({});'), ['list', 'map']);
    });
  });

  group('Collection library', () {
    test('measures collection length', () {
      expect(run('print length([1, 2, 3]);'), [3.0]);
    });

    test('appends elements', () {
      expect(run('let data = [1]; append(data, 2); print data;'), [
        [1.0, 2.0],
      ]);
    });

    test('removes elements', () {
      expect(run('let data = [1, 2]; print remove(data, 0); print data;'), [
        1.0,
        [2.0],
      ]);
    });

    test('checks membership', () {
      expect(run('print contains([1, 2], 2);'), [true]);
    });

    test('retrieves dictionary keys', () {
      expect(run('print keys({"a": 1, "b": 2});'), [
        ['a', 'b'],
      ]);
    });

    test('retrieves dictionary values', () {
      expect(run('print values({"a": 1, "b": 2});'), [
        [1.0, 2.0],
      ]);
    });

    test('sorts numeric lists', () {
      expect(run('print sort([3, 1, 2]);'), [
        [1.0, 2.0, 3.0],
      ]);
    });

    test('reverses lists', () {
      expect(run('print reverse([1, 2, 3]);'), [
        [3.0, 2.0, 1.0],
      ]);
    });
  });

  group('Mathematics and statistics', () {
    test('calculates square roots', () {
      expect(run('print sqrt(25);'), [5.0]);
    });

    test('calculates powers', () {
      expect(run('print pow(2, 3);'), [8.0]);
    });

    test('calculates absolute values', () {
      expect(run('print abs(-10);'), [10.0]);
    });

    test('rounds numbers', () {
      expect(run('print round(3.75); print floor(3.75); print ceil(3.75);'), [
        4.0,
        3.0,
        4.0,
      ]);
    });

    test('calculates trigonometric functions', () {
      expect(run('print sin(PI / 2);').single, closeTo(1, 0.000001));
    });

    test('calculates logarithms', () {
      expect(run('print log10(100);').single, closeTo(2, 0.000001));
    });

    test('calculates sum and mean', () {
      expect(run('print sum([2, 4, 6]); print mean([2, 4, 6]);'), [12.0, 4.0]);
    });

    test('calculates median', () {
      expect(run('print median([1, 3, 2, 4]);'), [2.5]);
    });

    test('calculates minimum and maximum', () {
      expect(run('print min([3, 1, 2]); print max([3, 1, 2]);'), [1.0, 3.0]);
    });

    test('calculates population variance', () {
      expect(run('print variance([2, 4]);'), [1.0]);
    });

    test('calculates standard deviation', () {
      expect(run('print stddev([2, 4]);'), [1.0]);
    });

    test('rejects empty mean input', () {
      expect(() => run('mean([]);'), throwsStateError);
    });

    test('rejects negative square roots', () {
      expect(() => run('sqrt(-1);'), throwsStateError);
    });
  });

  group('Strings', () {
    test('converts string case', () {
      expect(run('print upper("Flexx"); print lower("Flexx");'), [
        'FLEXX',
        'flexx',
      ]);
    });

    test('trims whitespace', () {
      expect(run('print trim("  Flexx  ");'), ['Flexx']);
    });

    test('splits strings', () {
      expect(run('print split("a,b,c", ",");'), [
        ['a', 'b', 'c'],
      ]);
    });

    test('joins strings', () {
      expect(run('print join(["a", "b"], "-");'), ['a-b']);
    });

    test('replaces strings', () {
      expect(run('print replace("Hello World", "World", "Flexx");'), [
        'Hello Flexx',
      ]);
    });

    test('extracts substrings', () {
      expect(run('print substring("Flexx Language", 0, 5);'), ['Flexx']);
    });

    test('supports string indexing', () {
      expect(run('print "Flexx"[0];'), ['F']);
    });

    test('checks prefixes and suffixes', () {
      expect(
        run('print startsWith("Flexx", "Fl"); print endsWith("Flexx", "xx");'),
        [true, true],
      );
    });

    test('repeats strings', () {
      expect(run('print repeat("ab", 3);'), ['ababab']);
    });
  });

  group('Compatibility', () {
    test('serializes collection instructions', () {
      final output = <Object?>[];

      final artifact = engine.build(
        'Flexx { let data = [1, 2]; print sum(data); }',
      );

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [3.0]);
    });

    test('serializes dictionary instructions', () {
      final output = <Object?>[];

      final artifact = engine.build('Flexx { print {"value": 50}["value"]; }');

      engine.runArtifact(artifact, onPrint: output.add);

      expect(output, [50.0]);
    });

    test('interpreter supports collection operations', () {
      final environment = Environment();

      final program = Parser(
        Lexer('''
          Flexx {
            let data = [10, 20];
            append(data, 30);
            let result = sum(data);
          }
        ''').scanTokens(),
      ).parse();

      Interpreter(environment).interpret(program);

      expect(environment.get('result'), 60.0);
    });
  });
}
