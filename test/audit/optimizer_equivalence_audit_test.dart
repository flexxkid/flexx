import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();
  const optimizer = BytecodeOptimizer();
  const codec = BytecodeCodec();

  List<String> execute(Bytecode code) {
    final output = <String>[];

    VirtualMachine(onPrint: (value) => output.add(value.toString())).run(code);

    return output;
  }

  void verify(String source, List<String> expected) {
    final original = engine.compile(source, strict: true);

    final optimized = optimizer.optimize(original).bytecode;

    final restored = codec.decode(codec.encode(optimized));

    expect(execute(original), expected);
    expect(execute(optimized), expected);
    expect(execute(restored), expected);
  }

  test('preserves arithmetic evaluation order', () {
    verify('Flexx { print 100 - 20 - 10; }', ['70.0']);
  });

  test('preserves floating-point operation order', () {
    verify('Flexx { print (0.1 + 0.2) + 0.3; }', [
      (0.1 + 0.2 + 0.3).toString(),
    ]);
  });

  test('preserves negative zero', () {
    verify('Flexx { print -0.0; }', ['-0.0']);
  });

  test('preserves string and number concatenation', () {
    verify('Flexx { print "Value: " + (10 + 20); }', ['Value: 30.0']);
  });

  test('preserves function side effects', () {
    verify(
      '''
Flexx {
  let calls = 0;

  fn value() {
    calls++;
    return 10 + 20;
  }

  print value() + value();
  print calls;
}
''',
      ['60.0', '2.0'],
    );
  });

  test('preserves left-to-right function evaluation', () {
    verify(
      '''
Flexx {
  fn first() {
    print "first";
    return 10;
  }

  fn second() {
    print "second";
    return 20;
  }

  print first() + second();
}
''',
      ['first', 'second', '30.0'],
    );
  });

  test('preserves short-circuit side effects', () {
    verify(
      '''
Flexx {
  let value = 0;

  print false && (value = 20);
  print true || (value = 30);
  print value;
}
''',
      ['false', 'true', '0.0'],
    );
  });

  test('preserves conditional expression side effects', () {
    verify(
      '''
Flexx {
  let value = 0;

  print true ? (value = 10) : (value = 20);
  print value;
}
''',
      ['10.0', '10.0'],
    );
  });

  test('preserves mutable closure state', () {
    verify(
      '''
Flexx {
  fn counter() {
    let count = 10 + 20;

    fn next() {
      count += 2 + 3;
      return count;
    }

    return next;
  }

  let next = counter();

  print next();
  print next();
}
''',
      ['35.0', '40.0'],
    );
  });

  test('preserves independent closure environments', () {
    verify(
      '''
Flexx {
  fn counter() {
    let count = 0;

    fn next() {
      count += 2 + 3;
      return count;
    }

    return next;
  }

  let first = counter();
  let second = counter();

  print first();
  print first();
  print second();
}
''',
      ['5.0', '10.0', '5.0'],
    );
  });

  test('preserves nested scope shadowing', () {
    verify(
      '''
Flexx {
  let value = 10 + 20;

  {
    let value = 30 + 40;
    print value;
  }

  print value;
}
''',
      ['70.0', '30.0'],
    );
  });

  test('preserves collection identity and mutation', () {
    verify(
      '''
Flexx {
  let first = [10 + 20, 30 + 40];
  let second = first;

  second[0] = 100 + 20;

  print first[0];
}
''',
      ['120.0'],
    );
  });

  test('preserves loop breaks and continues', () {
    verify(
      '''
Flexx {
  let total = 0;

  for (let i = 0; i < 10; i++) {
    if (i == 2) {
      continue;
    }

    if (i == 5) {
      break;
    }

    total += 2 + 3;
  }

  print total;
}
''',
      ['20.0'],
    );
  });

  test('preserves recursive function results', () {
    verify(
      '''
Flexx {
  fn factorial(n) {
    if (n <= 1) {
      return 1;
    }

    return n * factorial(n - 1);
  }

  print factorial(2 + 3);
}
''',
      ['120.0'],
    );
  });

  test('preserves division-by-zero behaviour', () {
    final original = engine.compile('Flexx { print 10 / 0; }', strict: true);

    final optimized = optimizer.optimize(original).bytecode;

    expect(execute(optimized), execute(original));
  });

  test('preserves arithmetic runtime errors', () {
    final original = engine.compile('Flexx { print true * 2; }', strict: true);

    final optimized = optimizer.optimize(original).bytecode;

    Object failure(Bytecode code) {
      try {
        execute(code);
      } catch (error) {
        return error;
      }

      throw StateError('Expected a runtime failure.');
    }

    final before = failure(original);
    final after = failure(optimized);

    expect(after.runtimeType, before.runtimeType);
    expect(after.toString(), before.toString());
  });

  test('preserves collection runtime errors', () {
    final original = engine.compile(
      'Flexx { print [10, 20][10 + 20]; }',
      strict: true,
    );

    final optimized = optimizer.optimize(original).bytecode;

    expect(() => execute(original), throwsA(isA<RangeError>()));

    expect(() => execute(optimized), throwsA(isA<RangeError>()));
  });
}
