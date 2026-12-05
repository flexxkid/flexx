import 'dart:io';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> execute(String source, {String filename = 'main.flexx'}) {
    final output = <Object?>[];

    final code = engine.compile(source, filename: filename, strict: true);

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  group('Function binding integrity', () {
    test('supports function reassignment inside a conditional', () {
      expect(
        execute('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second(a, b) {
    return a + b;
  }

  if (true) {
    first = second;
  }

  print first(10, 20);
}
'''),
        [30.0],
      );
    });

    test('preserves original function when reassignment is skipped', () {
      expect(
        execute('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second(a, b) {
    return a + b;
  }

  if (false) {
    first = second;
  }

  print first(10);
}
'''),
        [10.0],
      );
    });

    test('supports function reassignment through a closure', () {
      expect(
        execute('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second(a, b) {
    return a + b;
  }

  fn change() {
    first = second;
  }

  change();

  print first(10, 20);
}
'''),
        [30.0],
      );
    });

    test('supports a deferred call after function reassignment', () {
      expect(
        execute('''
Flexx {
  fn first(value) {
    return value;
  }

  fn second(a, b) {
    return a + b;
  }

  fn invoke() {
    return first(10, 20);
  }

  first = second;

  print invoke();
}
'''),
        [30.0],
      );
    });

    test('runtime rejects invalid dynamically resolved arity', () {
      final code = engine.compile('''
Flexx {
  fn calculate(value) {
    return value;
  }

  let operation = calculate;

  print operation(10, 20);
}
''', strict: true);

      expect(
        () => VirtualMachine(onPrint: (_) {}).run(code),
        throwsA(
          anyOf(isA<StateError>(), isA<ArgumentError>(), isA<Exception>()),
        ),
      );
    });
  });

  group('Module namespace integrity', () {
    late Directory workspace;

    setUp(() {
      workspace = Directory.systemTemp.createTempSync('flexx-namespace-audit-');
    });

    tearDown(() {
      workspace.deleteSync(recursive: true);
    });

    String moduleProgram(String module, String main) {
      File('${workspace.path}/module.flexx').writeAsStringSync(module);

      final mainFile = File('${workspace.path}/main.flexx');

      mainFile.writeAsStringSync(main);

      return mainFile.path;
    }

    test('protects exported constants from external mutation', () {
      const main = '''
Flexx {
  import "module.flexx" as module;

  module.value = 20;

  print module.value;
}
''';

      final filename = moduleProgram('''
Flexx {
  export const value = 10;
}
''', main);

      expect(
        () => execute(main, filename: filename),
        throwsA(
          anyOf(
            isA<FormatException>(),
            isA<StateError>(),
            isA<UnsupportedError>(),
            isA<Exception>(),
          ),
        ),
      );
    });

    test('protects module namespace from new private entries', () {
      const main = '''
Flexx {
  import "module.flexx" as module;

  module.secret = 99;

  print module.secret;
}
''';

      final filename = moduleProgram('''
Flexx {
  let secret = 10;

  export fn read() {
    return secret;
  }
}
''', main);

      expect(
        () => execute(main, filename: filename),
        throwsA(
          anyOf(
            isA<FormatException>(),
            isA<StateError>(),
            isA<UnsupportedError>(),
            isA<Exception>(),
          ),
        ),
      );
    });

    test('exported mutable values reflect internal updates', () {
      const main = '''
Flexx {
  import "module.flexx" as module;

  print module.count;
  module.increment();
  print module.count;
}
''';

      final filename = moduleProgram('''
Flexx {
  export let count = 0;

  export fn increment() {
    count++;
  }
}
''', main);

      expect(execute(main, filename: filename), [0.0, 1.0]);
    });

    test('rejects export declarations inside local scopes', () {
      const main = '''
Flexx {
  import "module.flexx" as module;
}
''';

      final filename = moduleProgram('''
Flexx {
  {
    export const value = 10;
  }
}
''', main);

      expect(
        () => engine.compile(main, filename: filename, strict: true),
        throwsA(isA<FlexxDiagnostic>()),
      );
    });

    test('rejects import declarations inside local scopes', () {
      const main = '''
Flexx {
  {
    import "module.flexx" as module;
  }
}
''';

      final filename = moduleProgram('''
Flexx {
  export const value = 10;
}
''', main);

      expect(
        () => engine.compile(main, filename: filename, strict: true),
        throwsA(isA<FlexxDiagnostic>()),
      );
    });
  });
}
