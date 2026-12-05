import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();
  const optimizer = BytecodeOptimizer();
  const codec = BytecodeCodec();

  Bytecode compile(String source) {
    return engine.compile(source, strict: true);
  }

  List<Object?> execute(Bytecode code) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  group('Optimizer stability', () {
    test('preserves original bytecode during optimization', () {
      final original = compile('Flexx { print (10 + 20) * (30 + 40); }');

      final before = codec.encode(original);

      optimizer.optimize(original);

      expect(codec.encode(original), before);
    });

    test('repeated optimization reaches a stable artifact', () {
      final original = compile('Flexx { print 10 + 20 + 30 + 40; }');

      final first = optimizer.optimize(original, maxPasses: 64).bytecode;

      final second = optimizer.optimize(first, maxPasses: 64).bytecode;

      expect(codec.encode(second), codec.encode(first));

      expect(execute(first), [100.0]);
      expect(execute(second), [100.0]);
    });

    test('preserves execution through repeated serialization', () {
      final original = compile('Flexx { print 10 + 20 * 30; }');

      var code = optimizer.optimize(original).bytecode;

      for (var i = 0; i < 5; i++) {
        code = codec.decode(codec.encode(code));
      }

      expect(execute(code), [610.0]);
    });

    test('preserves primitive type distinctions', () {
      final code = compile('''
Flexx {
  print type(10);
  print type("10");
  print type(true);
  print type(null);
}
''');

      expect(execute(optimizer.optimize(code).bytecode), [
        'number',
        'string',
        'boolean',
        'null',
      ]);
    });

    test('preserves non-finite arithmetic results', () {
      final original = compile('''
Flexx {
  print 10 / 0;
  print -10 / 0;
  print 0 / 0;
}
''');

      final optimized = optimizer.optimize(original).bytecode;

      expect(
        execute(optimized).map((v) => v.toString()).toList(),
        execute(original).map((v) => v.toString()).toList(),
      );
    });

    test('preserves signed zero through serialization', () {
      final code = compile('''
Flexx {
  print -0.0;
  print 0.0;
}
''');

      final optimized = optimizer.optimize(code).bytecode;

      final restored = codec.decode(codec.encode(optimized));

      expect(execute(restored).map((v) => v.toString()).toList(), [
        '-0.0',
        '0.0',
      ]);
    });

    test('preserves discarded expression side effects', () {
      final code = compile('''
Flexx {
  let value = 0;

  fn change() {
    value = 42;
    return 10 + 20;
  }

  change();

  print value;
}
''');

      expect(execute(optimizer.optimize(code).bytecode), [42.0]);
    });
  });

  group('Virtual machine recovery', () {
    test('supports execution after arithmetic failure', () {
      final output = <Object?>[];

      final machine = VirtualMachine(onPrint: output.add);

      expect(
        () => machine.run(compile('Flexx { print true * 10; }')),
        throwsA(isA<Exception>()),
      );

      machine.run(compile('Flexx { print 42; }'));

      expect(output, [42.0]);
      expect(machine.stack, isEmpty);
    });

    test('supports execution after a nested function failure', () {
      final output = <Object?>[];

      final machine = VirtualMachine(onPrint: output.add);

      expect(
        () => machine.run(
          compile('''
Flexx {
  fn fail() {
    return true * 10;
  }

  print fail();
}
'''),
        ),
        throwsA(isA<Exception>()),
      );

      machine.run(compile('Flexx { print 100; }'));

      expect(output, [100.0]);
      expect(machine.stack, isEmpty);
    });

    test('supports execution after collection failure', () {
      final output = <Object?>[];

      final machine = VirtualMachine(onPrint: output.add);

      expect(
        () => machine.run(compile('Flexx { print [10][100]; }')),
        throwsA(isA<RangeError>()),
      );

      machine.run(compile('Flexx { print 50; }'));

      expect(output, [50.0]);
    });

    test('preserves independent VM environments', () {
      final code = compile('''
Flexx {
  let count = 0;
  count++;

  print count;
}
''');

      expect(execute(code), [1.0]);
      expect(execute(code), [1.0]);
    });

    test('optimized closures remain independent between executions', () {
      final original = compile('''
Flexx {
  fn counter() {
    let count = 0;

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
''');

      final optimized = optimizer.optimize(original).bytecode;

      expect(execute(optimized), [5.0, 10.0]);
      expect(execute(optimized), [5.0, 10.0]);
    });

    test('serialized artifacts preserve independent execution', () {
      final code = compile('''
Flexx {
  let values = [10, 20];

  values[0] = values[0] + 5;

  print values[0];
}
''');

      final restored = codec.decode(codec.encode(code));

      expect(execute(restored), [15.0]);
      expect(execute(restored), [15.0]);
    });
  });
}
