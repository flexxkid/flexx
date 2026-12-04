import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  Set<int> mappedLines(Bytecode bytecode) {
    return bytecode.sourceLocations.values
        .map((location) => location.line)
        .toSet();
  }

  test('preserves source positions after blank lines', () {
    final code = engine.compile('''
Flexx {

  let value = 10;

  print value;
}
''');

    expect(mappedLines(code), containsAll([3, 5]));
  });

  test('preserves source positions after comments', () {
    final code = engine.compile('''
Flexx {
  // First comment
  /* Second comment */
  print 10;
}
''');

    expect(mappedLines(code), contains(4));
  });

  test('source addresses remain inside instruction bounds', () {
    final code = engine.compile('''
Flexx {
  let x = 10;
  print x;
}
''');

    for (final entry in code.sourceLocations.entries) {
      expect(entry.key, greaterThanOrEqualTo(0));
      expect(entry.key, lessThan(code.instructions.length));
      expect(entry.value.line, greaterThan(0));
      expect(entry.value.column, greaterThan(0));
    }
  });

  test('nested functions retain original source locations', () {
    final code = engine.compile('''
Flexx {
  fn calculate() {
    return 10 + 20;
  }

  print calculate();
}
''');

    final function = code.constants.whereType<FunctionPrototype>().single;

    expect(mappedLines(function.bytecode), contains(3));
    expect(function.bytecode.locationAt(0)?.line, 3);
  });

  test('serialization preserves source location metadata', () {
    final original = engine.compile('''
Flexx {
  let value = 10;
  print value;
}
''');

    const codec = BytecodeCodec();

    final restored = engine.load(codec.encode(original));

    expect(restored.sourceLocations.length, original.sourceLocations.length);

    for (final entry in original.sourceLocations.entries) {
      final location = restored.locationAt(entry.key);

      expect(location, isNotNull);
      expect(location!.file, entry.value.file);
      expect(location.line, entry.value.line);
      expect(location.column, entry.value.column);
    }
  });

  test('optimization retains meaningful source boundaries', () {
    final result = engine.optimize('''
Flexx {
  let value = 10 + 20 + 30;
  print value;
}
''');

    expect(mappedLines(result.bytecode), containsAll([2, 3]));
  });
}
