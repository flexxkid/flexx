import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> execute(String source) {
    final output = <Object?>[];

    final code = engine.compile(source, strict: true);

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  void reject(String source) {
    expect(
      () => engine.compile(source, strict: true),
      throwsA(isA<FormatException>()),
    );
  }

  group('Semantic audit: declarations', () {
    test('rejects undefined variables', () {
      reject('Flexx { print missing; }');
    });

    test('rejects assignment to undefined variables', () {
      reject('Flexx { missing = 10; }');
    });

    test('rejects duplicate variable declarations', () {
      reject('''
Flexx {
  let value = 10;
  let value = 20;
}
''');
    });

    test('rejects duplicate constant declarations', () {
      reject('''
Flexx {
  const value = 10;
  const value = 20;
}
''');
    });

    test('rejects constant reassignment', () {
      reject('''
Flexx {
  const value = 10;
  value = 20;
}
''');
    });

    test('rejects compound assignment to constants', () {
      reject('''
Flexx {
  const value = 10;
  value += 5;
}
''');
    });

    test('rejects incrementing constants', () {
      reject('''
Flexx {
  const value = 10;
  value++;
}
''');
    });

    test('permits mutable variable reassignment', () {
      expect(
        execute('''
Flexx {
  let value = 10;
  value = 20;
  print value;
}
'''),
        [20.0],
      );
    });

    test('protects the built-in PI constant', () {
      reject('Flexx { PI = 10; }');
    });
  });

  group('Semantic audit: lexical scoping', () {
    test('allows nested variable shadowing', () {
      expect(
        execute('''
Flexx {
  let value = 10;

  {
    let value = 20;
    print value;
  }

  print value;
}
'''),
        [20.0, 10.0],
      );
    });

    test('updates variables in enclosing scopes', () {
      expect(
        execute('''
Flexx {
  let value = 10;

  {
    value = 30;
  }

  print value;
}
'''),
        [30.0],
      );
    });

    test('rejects references to expired local variables', () {
      reject('''
Flexx {
  {
    let local = 10;
  }

  print local;
}
''');
    });

    test('rejects reassignment of enclosing constants', () {
      reject('''
Flexx {
  const value = 10;

  {
    value = 20;
  }
}
''');
    });

    test('isolates sibling scopes', () {
      reject('''
Flexx {
  {
    let first = 10;
  }

  {
    print first;
  }
}
''');
    });

    test('isolates loop initializer variables', () {
      reject('''
Flexx {
  for (let i = 0; i < 3; i++) {
    print i;
  }

  print i;
}
''');
    });
  });

  group('Semantic audit: functions', () {
    test('rejects missing function arguments', () {
      reject('''
Flexx {
  fn add(a, b) {
    return a + b;
  }

  print add(10);
}
''');
    });

    test('rejects excessive function arguments', () {
      reject('''
Flexx {
  fn value() {
    return 10;
  }

  print value(20);
}
''');
    });

    test('rejects duplicate parameter names', () {
      reject('''
Flexx {
  fn add(a, a) {
    return a;
  }

  print add(1, 2);
}
''');
    });

    test('supports recursive function resolution', () {
      expect(
        execute('''
Flexx {
  fn factorial(n) {
    if (n <= 1) {
      return 1;
    }

    return n * factorial(n - 1);
  }

  print factorial(5);
}
'''),
        [120.0],
      );
    });

    test('isolates function parameters from global variables', () {
      expect(
        execute('''
Flexx {
  let value = 10;

  fn change(value) {
    value = 30;
    return value;
  }

  print change(20);
  print value;
}
'''),
        [30.0, 10.0],
      );
    });

    test('rejects references to another function parameter', () {
      reject('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second() {
    return value;
  }

  print second();
}
''');
    });

    test('supports function values assigned to variables', () {
      expect(
        execute('''
Flexx {
  fn twice(value) {
    return value * 2;
  }

  let operation = twice;
  print operation(10);
}
'''),
        [20.0],
      );
    });

    test('supports mutable function rebinding', () {
      expect(
        execute('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second(a, b) {
    return a + b;
  }

  let operation = first;
  operation = second;

  print operation(10, 20);
}
'''),
        [30.0],
      );
    });
  });

  group('Semantic audit: closures', () {
    test('captures enclosing variables', () {
      expect(
        execute('''
Flexx {
  fn factory(value) {
    fn read() {
      return value;
    }

    return read;
  }

  let reader = factory(42);
  print reader();
}
'''),
        [42.0],
      );
    });

    test('preserves mutable closure state', () {
      expect(
        execute('''
Flexx {
  fn counter() {
    let count = 0;

    fn next() {
      count++;
      return count;
    }

    return next;
  }

  let next = counter();

  print next();
  print next();
  print next();
}
'''),
        [1.0, 2.0, 3.0],
      );
    });

    test('isolates independent closure instances', () {
      expect(
        execute('''
Flexx {
  fn counter() {
    let count = 0;

    fn next() {
      count++;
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
'''),
        [1.0, 2.0, 1.0],
      );
    });
  });

  group('Semantic audit: diagnostic codes', () {
    test('reports undefined variable diagnostic', () {
      expect(
        () => engine.compile('Flexx { print missing; }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4001',
          ),
        ),
      );
    });

    test('reports constant assignment diagnostic', () {
      expect(
        () => engine.compile('Flexx { const x = 1; x = 2; }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4002',
          ),
        ),
      );
    });

    test('reports duplicate declaration diagnostic', () {
      expect(
        () => engine.compile('Flexx { let x = 1; let x = 2; }', strict: true),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4003',
          ),
        ),
      );
    });

    test('reports function argument diagnostic', () {
      expect(
        () => engine.compile(
          'Flexx { fn f(x) { return x; } print f(); }',
          strict: true,
        ),
        throwsA(
          isA<FlexxDiagnostic>().having(
            (error) => error.code,
            'code',
            'FLX4004',
          ),
        ),
      );
    });
  });
}
