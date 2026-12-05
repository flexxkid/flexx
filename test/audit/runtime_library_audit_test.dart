import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  Bytecode compile(String source) {
    return engine.compile(source, strict: true);
  }

  List<Object?> execute(String source) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(compile(source));

    return output;
  }

  group('Numeric runtime integrity', () {
    test('preserves decimal arithmetic', () {
      expect(execute('Flexx { print 12.5 * 4; }'), [50.0]);
    });

    test('preserves negative arithmetic', () {
      expect(execute('Flexx { print -10 + -20; }'), [-30.0]);
    });

    test('calculates integer remainder', () {
      expect(execute('Flexx { print 17 % 5; }'), [2.0]);
    });

    test('preserves floating-point infinity', () {
      expect(execute('Flexx { print 10 / 0; }').single, double.infinity);
    });

    test('preserves floating-point NaN', () {
      final result = execute('Flexx { print 0 / 0; }').single as num;

      expect(result.isNaN, isTrue);
    });

    test('rejects invalid numeric operands', () {
      expect(
        () => execute('Flexx { print "abc" * 10; }'),
        throwsA(isA<Exception>()),
      );
    });

    test('preserves numeric conversions', () {
      expect(execute('Flexx { print number("42.5"); }'), [42.5]);
    });

    test('preserves string conversions', () {
      expect(execute('Flexx { print string(42); }'), ['42.0']);
    });
  });

  group('Collection runtime integrity', () {
    test('supports empty lists', () {
      expect(execute('Flexx { print length([]); }'), [0]);
    });

    test('supports empty dictionaries', () {
      expect(execute('Flexx { print length({}); }'), [0]);
    });

    test('supports first and last list indexes', () {
      expect(
        execute('''
Flexx {
  let values = [10, 20, 30];

  print values[0];
  print values[2];
}
'''),
        [10.0, 30.0],
      );
    });

    test('rejects negative list indexes', () {
      expect(
        () => execute('Flexx { print [10][-1]; }'),
        throwsA(isA<RangeError>()),
      );
    });

    test('rejects indexes equal to list length', () {
      expect(
        () => execute('Flexx { print [10][1]; }'),
        throwsA(isA<RangeError>()),
      );
    });

    test('rejects indexing empty lists', () {
      expect(
        () => execute('Flexx { print [][0]; }'),
        throwsA(isA<RangeError>()),
      );
    });

    test('rejects fractional indexes', () {
      expect(
        () => execute('Flexx { print [10,20][0.5]; }'),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects non-finite indexes', () {
      expect(
        () => execute('Flexx { print [10][1 / 0]; }'),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects boolean indexes', () {
      expect(
        () => execute('Flexx { print [10][true]; }'),
        throwsA(isA<StateError>()),
      );
    });

    test('preserves list alias mutation', () {
      expect(
        execute('''
Flexx {
  let first = [10, 20];
  let second = first;

  second[0] = 42;

  print first[0];
}
'''),
        [42.0],
      );
    });

    test('supports heterogeneous list values', () {
      expect(
        execute('''
Flexx {
  let values = [10, "text", true, null];

  print values[0];
  print values[1];
  print values[2];
  print values[3];
}
'''),
        [10.0, 'text', true, null],
      );
    });

    test('supports nested collection updates', () {
      expect(
        execute('''
Flexx {
  let values = [[10,20],[30,40]];

  values[1][0] = 99;

  print values[1][0];
}
'''),
        [99.0],
      );
    });

    test('supports dictionary insertion', () {
      expect(
        execute('''
Flexx {
  let data = {};

  data["value"] = 42;

  print data["value"];
}
'''),
        [42.0],
      );
    });

    test('rejects missing dictionary keys', () {
      expect(
        () => execute('Flexx { print {}["missing"]; }'),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Dictionary key not found'),
          ),
        ),
      );
    });

    test('rejects collection objects as dictionary keys', () {
      expect(
        () => execute('''
Flexx {
  let data = {};
  data[[1,2]] = 42;
}
'''),
        throwsA(isA<StateError>()),
      );
    });

    test('supports null dictionary values', () {
      expect(
        execute('''
Flexx {
  let data = {"value": null};

  print contains(data, "value");
  print data["value"];
}
'''),
        [true, null],
      );
    });
  });

  group('Unicode string integrity', () {
    test('supports ordinary character indexing', () {
      expect(execute('Flexx { print "Flexx"[0]; }'), ['F']);
    });

    test('supports final character indexing', () {
      expect(execute('Flexx { print "Flexx"[4]; }'), ['x']);
    });

    test('indexes Unicode supplementary characters', () {
      expect(execute('Flexx { print "A😀B"[1]; }'), ['😀']);
    });

    test('preserves indexing after Unicode characters', () {
      expect(execute('Flexx { print "A😀B"[2]; }'), ['B']);
    });

    test('rejects negative string indexes', () {
      expect(
        () => execute('Flexx { print "Flexx"[-1]; }'),
        throwsA(isA<RangeError>()),
      );
    });

    test('rejects indexing empty strings', () {
      expect(
        () => execute('Flexx { print ""[0]; }'),
        throwsA(isA<RangeError>()),
      );
    });

    test('rejects out-of-range Unicode indexes', () {
      expect(
        () => execute('Flexx { print "😀"[1]; }'),
        throwsA(isA<RangeError>()),
      );
    });
  });

  group('Standard library integrity', () {
    test('reports primitive types', () {
      expect(
        execute('''
Flexx {
  print type(10);
  print type(true);
  print type("text");
  print type(null);
  print type([]);
  print type({});
}
'''),
        ['number', 'boolean', 'string', 'null', 'list', 'map'],
      );
    });

    test('supports boolean string conversion', () {
      expect(
        execute('''
Flexx {
  print boolean("true");
  print boolean("false");
  print boolean("");
}
'''),
        [true, false, false],
      );
    });

    test('supports boolean numeric conversion', () {
      expect(
        execute('''
Flexx {
  print boolean(0);
  print boolean(10);
}
'''),
        [false, true],
      );
    });

    test('supports dictionary key membership', () {
      expect(
        execute('''
Flexx {
  let data = {"value": 42};

  print contains(data, "value");
  print contains(data, "missing");
}
'''),
        [true, false],
      );
    });

    test('supports collection membership', () {
      expect(
        execute('''
Flexx {
  let values = [10,20,30];

  print contains(values, 20);
  print contains(values, 40);
}
'''),
        [true, false],
      );
    });

    test('supports dictionary key enumeration', () {
      expect(
        execute('''
Flexx {
  let data = {"first": 10, "second": 20};

  print length(keys(data));
}
'''),
        [2],
      );
    });

    test('supports dictionary value enumeration', () {
      expect(
        execute('''
Flexx {
  let data = {"first": 10, "second": 20};

  print length(values(data));
}
'''),
        [2],
      );
    });

    test('rejects invalid collection library arguments', () {
      expect(
        () => execute('Flexx { print length(42); }'),
        throwsA(anyOf(isA<StateError>(), isA<Exception>())),
      );
    });
  });

  group('Function execution integrity', () {
    test('supports bounded recursion', () {
      expect(
        execute('''
Flexx {
  fn sum(n) {
    if (n <= 0) {
      return 0;
    }

    return n + sum(n - 1);
  }

  print sum(10);
}
'''),
        [55.0],
      );
    });

    test('enforces maximum call depth', () {
      final code = compile('''
Flexx {
  fn recurse() {
    return recurse();
  }

  print recurse();
}
''');

      final machine = VirtualMachine(maxCallDepth: 16, onPrint: (_) {});

      expect(
        () => machine.run(code),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Maximum function call depth'),
          ),
        ),
      );
    });

    test('rejects non-callable values', () {
      expect(
        () => execute('''
Flexx {
  let value = 10;

  print value();
}
'''),
        throwsA(isA<StateError>()),
      );
    });

    test('preserves returned collections', () {
      expect(
        execute('''
Flexx {
  fn create() {
    return [10,20,30];
  }

  let result = create();

  print result[1];
}
'''),
        [20.0],
      );
    });

    test('retains caller values across nested calls', () {
      expect(
        execute('''
Flexx {
  fn twice(value) {
    return value * 2;
  }

  print 100 + twice(10) + twice(20);
}
'''),
        [160.0],
      );
    });

    test('preserves closure state after returning', () {
      expect(
        execute('''
Flexx {
  fn counter() {
    let count = 0;

    fn increment() {
      count++;
      return count;
    }

    return increment;
  }

  let next = counter();

  print next();
  print next();
}
'''),
        [1.0, 2.0],
      );
    });
  });
}
