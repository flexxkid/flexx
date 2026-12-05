import 'dart:io';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  late Directory workspace;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('flexx-module-audit-');
  });

  tearDown(() {
    if (workspace.existsSync()) {
      workspace.deleteSync(recursive: true);
    }
  });

  File write(String path, String source) {
    final file = File('${workspace.path}/$path');

    file.parent.createSync(recursive: true);
    file.writeAsStringSync(source);

    return file;
  }

  Bytecode compile(String source) {
    final main = write('main.flexx', source);

    return engine.compile(source, filename: main.path, strict: true);
  }

  List<Object?> execute(Bytecode code) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  group('Module audit: resolution', () {
    test('resolves relative module paths', () {
      write('modules/math.flexx', '''
Flexx {
  export fn twice(value) {
    return value * 2;
  }
}
''');

      final code = compile('''
Flexx {
  import "modules/math.flexx" as math;

  print math.twice(10);
}
''');

      expect(execute(code), [20.0]);
    });

    test('rejects missing module files', () {
      expect(
        () => compile('''
Flexx {
  import "missing.flexx" as missing;
}
'''),
        throwsA(isA<FormatException>()),
      );
    });

    test('resolves nested module imports', () {
      write('modules/math.flexx', '''
Flexx {
  export fn twice(value) {
    return value * 2;
  }
}
''');

      write('modules/services.flexx', '''
Flexx {
  import "math.flexx" as math;

  export fn calculate(value) {
    return math.twice(value) + 10;
  }
}
''');

      final code = compile('''
Flexx {
  import "modules/services.flexx" as services;

  print services.calculate(10);
}
''');

      expect(execute(code), [30.0]);
    });

    test('resolves parent directory imports', () {
      write('shared.flexx', '''
Flexx {
  export const value = 42;
}
''');

      write('modules/service.flexx', '''
Flexx {
  import "../shared.flexx" as shared;

  export fn read() {
    return shared.value;
  }
}
''');

      final code = compile('''
Flexx {
  import "modules/service.flexx" as service;

  print service.read();
}
''');

      expect(execute(code), [42.0]);
    });
  });

  group('Module audit: isolation', () {
    test('exposes exported constants', () {
      write('module.flexx', '''
Flexx {
  export const rate = 16;
}
''');

      final code = compile('''
Flexx {
  import "module.flexx" as module;

  print module.rate;
}
''');

      expect(execute(code), [16.0]);
    });

    test('allows exported functions to access private state', () {
      write('module.flexx', '''
Flexx {
  let secret = 42;

  export fn read() {
    return secret;
  }
}
''');

      final code = compile('''
Flexx {
  import "module.flexx" as module;

  print module.read();
}
''');

      expect(execute(code), [42.0]);
    });

    test('does not expose private declarations', () {
      write('module.flexx', '''
Flexx {
  let secret = 42;

  export fn read() {
    return secret;
  }
}
''');

      expect(
        () => execute(
          compile('''
Flexx {
  import "module.flexx" as module;

  print module.secret;
}
'''),
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Dictionary key not found: secret'),
          ),
        ),
      );
    });

    test('isolates identical declarations across modules', () {
      write('first.flexx', '''
Flexx {
  export const value = 10;
}
''');

      write('second.flexx', '''
Flexx {
  export const value = 20;
}
''');

      final code = compile('''
Flexx {
  import "first.flexx" as first;
  import "second.flexx" as second;

  print first.value;
  print second.value;
}
''');

      expect(execute(code), [10.0, 20.0]);
    });

    test('preserves private mutable module state', () {
      write('counter.flexx', '''
Flexx {
  let count = 0;

  export fn next() {
    count++;
    return count;
  }
}
''');

      final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  print counter.next();
  print counter.next();
}
''');

      expect(execute(code), [1.0, 2.0]);
    });
  });

  group('Module audit: initialization and caching', () {
    test('initializes a module only once', () {
      write('module.flexx', '''
Flexx {
  print "initialized";

  export const value = 10;
}
''');

      final code = compile('''
Flexx {
  import "module.flexx" as first;
  import "module.flexx" as second;

  print first.value;
  print second.value;
}
''');

      expect(execute(code), ['initialized', 10.0, 10.0]);
    });

    test('shares module state across import aliases', () {
      write('counter.flexx', '''
Flexx {
  let count = 0;

  export fn next() {
    count++;
    return count;
  }
}
''');

      final code = compile('''
Flexx {
  import "counter.flexx" as first;
  import "counter.flexx" as second;

  print first.next();
  print second.next();
}
''');

      expect(execute(code), [1.0, 2.0]);
    });

    test('normalizes equivalent module paths', () {
      write('module.flexx', '''
Flexx {
  print "initialized";

  export const value = 10;
}
''');

      final code = compile('''
Flexx {
  import "module.flexx" as first;
  import "./module.flexx" as second;

  print first.value;
  print second.value;
}
''');

      expect(execute(code), ['initialized', 10.0, 10.0]);
    });
  });

  group('Module audit: circular dependencies', () {
    test('rejects direct self imports', () {
      write('module.flexx', '''
Flexx {
  import "module.flexx" as self;
}
''');

      expect(
        () => compile('''
Flexx {
  import "module.flexx" as module;
}
'''),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects indirect circular imports', () {
      write('first.flexx', '''
Flexx {
  import "second.flexx" as second;
}
''');

      write('second.flexx', '''
Flexx {
  import "third.flexx" as third;
}
''');

      write('third.flexx', '''
Flexx {
  import "first.flexx" as first;
}
''');

      expect(
        () => compile('''
Flexx {
  import "first.flexx" as first;
}
'''),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Module audit: invalid declarations', () {
    test('rejects duplicate module aliases', () {
      write('first.flexx', '''
Flexx {
  export const value = 10;
}
''');

      write('second.flexx', '''
Flexx {
  export const value = 20;
}
''');

      expect(
        () => compile('''
Flexx {
  import "first.flexx" as module;
  import "second.flexx" as module;
}
'''),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects malformed imported source', () {
      write('invalid.flexx', '''
Flexx {
  export const value = ;
}
''');

      expect(
        () => compile('''
Flexx {
  import "invalid.flexx" as module;
}
'''),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('Module audit: artifact compatibility', () {
    test('compiled modules execute without original files', () {
      final module = write('module.flexx', '''
Flexx {
  export fn calculate() {
    return 10 * 20;
  }
}
''');

      final code = compile('''
Flexx {
  import "module.flexx" as module;

  print module.calculate();
}
''');

      final artifact = const BytecodeCodec().encode(code);

      module.deleteSync();

      final restored = engine.load(artifact);

      expect(execute(restored), [200.0]);
    });

    test('optimizer preserves imported function behaviour', () {
      write('module.flexx', '''
Flexx {
  export fn calculate() {
    return 10 + 20 + 30;
  }
}
''');

      final original = compile('''
Flexx {
  import "module.flexx" as module;

  print module.calculate();
}
''');

      final optimized = const BytecodeOptimizer().optimize(original).bytecode;

      expect(execute(optimized), execute(original));
    });
  });
}
