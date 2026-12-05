import 'dart:io';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  late Directory workspace;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('flexx-live-module-');
  });

  tearDown(() {
    workspace.deleteSync(recursive: true);
  });

  Bytecode compile(String source) {
    File('${workspace.path}/counter.flexx').writeAsStringSync('''
Flexx {
  let secret = 99;

  export let count = 0;

  export const step = 2;

  export fn increment() {
    count += step;
  }

  export fn reset() {
    count = 0;
  }

  export fn privateValue() {
    return secret;
  }
}
''');

    return engine.compile(
      source,
      filename: '${workspace.path}/main.flexx',
      strict: true,
    );
  }

  List<Object?> execute(Bytecode code) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  test('exported values reflect multiple internal updates', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  print counter.count;

  counter.increment();
  print counter.count;

  counter.increment();
  print counter.count;

  counter.reset();
  print counter.count;
}
''');

    expect(execute(code), [0.0, 2.0, 4.0, 0.0]);
  });

  test('multiple import aliases share live bindings', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as first;
  import "./counter.flexx" as second;

  first.increment();

  print second.count;

  second.increment();

  print first.count;
}
''');

    expect(execute(code), [2.0, 4.0]);
  });

  test('namespace references retain live binding behaviour', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  let reference = counter;

  counter.increment();

  print reference.count;
}
''');

    expect(execute(code), [2.0]);
  });

  test('prevents external mutation of exported constants', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.step = 100;
}
''');

    expect(
      () => execute(code),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          contains('Module namespaces are read-only'),
        ),
      ),
    );
  });

  test('prevents external mutation of exported variables', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.count = 100;
}
''');

    expect(() => execute(code), throwsA(isA<StateError>()));
  });

  test('prevents external replacement of exported functions', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.increment = 100;
}
''');

    expect(() => execute(code), throwsA(isA<StateError>()));
  });

  test('prevents insertion of unexported namespace entries', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.secret = 100;
}
''');

    expect(() => execute(code), throwsA(isA<StateError>()));
  });

  test('protects namespace mutations through index syntax', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter["step"] = 100;
}
''');

    expect(() => execute(code), throwsA(isA<StateError>()));
  });

  test('retains private module state', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  print counter.privateValue();
}
''');

    expect(execute(code), [99.0]);
  });

  test('retains ordinary dictionary mutation behaviour', () {
    final code = engine.compile('''
Flexx {
  let data = {"value": 10};

  data["value"] = 20;

  print data["value"];
}
''', strict: true);

    expect(execute(code), [20.0]);
  });

  test('namespace survives artifact serialization', () {
    final original = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.increment();
  print counter.count;
}
''');

    final artifact = const BytecodeCodec().encode(original);

    File('${workspace.path}/counter.flexx').deleteSync();

    expect(execute(engine.load(artifact)), [2.0]);
  });

  test('optimization preserves live module exports', () {
    final original = compile('''
Flexx {
  import "counter.flexx" as counter;

  counter.increment();
  counter.increment();

  print counter.count;
}
''');

    final optimized = const BytecodeOptimizer().optimize(original).bytecode;

    expect(execute(optimized), execute(original));

    expect(execute(optimized), [4.0]);
  });

  test('dictionary inspection exposes exported names only', () {
    final code = compile('''
Flexx {
  import "counter.flexx" as counter;

  print contains(counter, "count");
  print contains(counter, "secret");
}
''');

    expect(execute(code), [true, false]);
  });
}
