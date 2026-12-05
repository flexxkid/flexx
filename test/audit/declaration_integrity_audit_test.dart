import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  Matcher duplicateDeclaration() {
    return isA<FlexxDiagnostic>().having(
      (error) => error.code,
      'diagnostic code',
      'FLX4003',
    );
  }

  void reject(String source) {
    expect(
      () => engine.compile(source, strict: true),
      throwsA(duplicateDeclaration()),
    );
  }

  List<Object?> execute(String source) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add)
        .run(engine.compile(source, strict: true));

    return output;
  }

  group('Declaration integrity', () {
    test('rejects mutable declaration over constant', () {
      reject('''
Flexx {
  const value = 10;
  let value = 20;
}
''');
    });

    test('rejects constant declaration over mutable variable', () {
      reject('''
Flexx {
  let value = 10;
  const value = 20;
}
''');
    });

    test('rejects duplicate function names', () {
      reject('''
Flexx {
  fn calculate() {
    return 10;
  }

  fn calculate() {
    return 20;
  }
}
''');
    });

    test('rejects variable declaration over function name', () {
      reject('''
Flexx {
  fn calculate() {
    return 10;
  }

  let calculate = 20;
}
''');
    });

    test('rejects function declaration over variable name', () {
      reject('''
Flexx {
  let calculate = 10;

  fn calculate() {
    return 20;
  }
}
''');
    });

    test('rejects local redeclaration of function parameter', () {
      reject('''
Flexx {
  fn calculate(value) {
    let value = 20;
    return value;
  }
}
''');
    });

    test('rejects duplicate declarations within nested block', () {
      reject('''
Flexx {
  {
    let value = 10;
    let value = 20;
  }
}
''');
    });

    test('permits shadowing in nested blocks', () {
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

    test('permits identical names in independent scopes', () {
      expect(
        execute('''
Flexx {
  {
    let value = 10;
    print value;
  }

  {
    let value = 20;
    print value;
  }
}
'''),
        [10.0, 20.0],
      );
    });

    test('permits repeated assignment without redeclaration', () {
      expect(
        execute('''
Flexx {
  let value = 10;
  value = 20;
  value = 30;

  print value;
}
'''),
        [30.0],
      );
    });

    test('protects the global PI declaration', () {
      reject('''
Flexx {
  let PI = 10;
}
''');
    });

    test('reports the location of the duplicate declaration', () {
      expect(
        () => engine.compile('''
Flexx {
  let value = 10;
  let value = 20;
}
''', strict: true),
        throwsA(
          isA<FlexxDiagnostic>()
              .having((error) => error.code, 'diagnostic code', 'FLX4003')
              .having((error) => error.line, 'source line', 3)
              .having((error) => error.column, 'source column', 7),
        ),
      );
    });
  });
}
