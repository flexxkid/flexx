import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();
  const optimizer = BytecodeOptimizer();

  List<Object?> execute(Bytecode bytecode) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(bytecode);

    return output;
  }

  void verifyParity(String source) {
    final original = engine.compile(source, strict: true);

    final result = optimizer.optimize(original);

    expect(execute(result.bytecode), execute(original));
  }

  group('Constant folding', () {
    test('folds numeric addition', () {
      final result = engine.optimize('Flexx { print 10 + 20; }');

      expect(result.report.foldedExpressions, 1);
      expect(execute(result.bytecode), [30.0]);

      expect(result.report.instructionsSaved, 2);
    });

    test('folds numeric subtraction', () {
      final result = engine.optimize('Flexx { print 100 - 40; }');

      expect(execute(result.bytecode), [60.0]);
      expect(result.report.foldedExpressions, 1);
    });

    test('folds numeric multiplication', () {
      final result = engine.optimize('Flexx { print 7 * 8; }');

      expect(execute(result.bytecode), [56.0]);
      expect(result.report.foldedExpressions, 1);
    });

    test('preserves string concatenation', () {
      verifyParity('Flexx { print "Flexx" + 10; }');
    });

    test('preserves division instructions', () {
      final result = engine.optimize('Flexx { print 100 / 4; }');

      expect(result.report.foldedExpressions, 0);
      expect(execute(result.bytecode), [25.0]);
    });

    test('preserves modulo instructions', () {
      verifyParity('Flexx { print 17 % 5; }');
    });
  });

  group('Constant pool optimization', () {
    test('deduplicates numeric constants', () {
      final result = engine.optimize('Flexx { print 10; print 10; print 10; }');

      expect(result.bytecode.constants, [10.0]);

      expect(execute(result.bytecode), [10.0, 10.0, 10.0]);
    });

    test('deduplicates string constants', () {
      final result = engine.optimize('Flexx { print "hello"; print "hello"; }');

      expect(result.bytecode.constants.length, 1);
    });

    test('preserves distinct primitive types', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.constant, 1),
          Instruction(OpCode.constant, 2),
          Instruction(OpCode.constant, 3),
          Instruction(OpCode.halt),
        ],
        constants: const [1, 1.0, true, '1'],
      );

      final result = optimizer.optimize(code);

      expect(result.bytecode.constants.length, 4);
    });

    test('preserves negative zero', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.constant, 1),
          Instruction(OpCode.halt),
        ],
        constants: const [0.0, -0.0],
      );

      final result = optimizer.optimize(code);

      expect(result.bytecode.constants.length, 2);

      final negative = result.bytecode.constants.last as double;

      expect(negative.isNegative, isTrue);
    });

    test('removes unused constants', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.print),
          Instruction(OpCode.halt),
        ],
        constants: const [10.0, 99.0, 'unused'],
      );

      final result = optimizer.optimize(code);

      expect(result.bytecode.constants, [10.0]);
    });
  });

  group('Instruction elimination', () {
    test('removes an unmapped discarded constant', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.pop),
          Instruction(OpCode.halt),
        ],
        constants: const [10.0],
      );

      final result = optimizer.optimize(code);

      expect(result.bytecode.instructions.length, 1);

      expect(result.bytecode.constants, isEmpty);
    });

    test('preserves jump destinations', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.jump, 2),
          Instruction(OpCode.halt),
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.pop),
          Instruction(OpCode.halt),
        ],
        constants: const [10.0],
      );

      final result = optimizer.optimize(code);

      expect(result.bytecode.instructions.first.operand, 2);

      expect(result.bytecode.instructions.length, 5);
    });
  });

  group('Control flow compatibility', () {
    test('preserves conditional branches', () {
      verifyParity('''
Flexx {
  let value = 10 + 20;

  if (value > 10) {
    print 5 * 6;
  } else {
    print 1 + 2;
  }
}
''');
    });

    test('preserves while loops', () {
      verifyParity('''
Flexx {
  let x = 0;

  while (x < 5) {
    print 2 * 3;
    x++;
  }
}
''');
    });

    test('preserves for loops', () {
      verifyParity('''
Flexx {
  for (let i = 0; i < 4; i++) {
    print 8 + 2;
  }
}
''');
    });

    test('preserves logical short circuiting', () {
      verifyParity('''
Flexx {
  let x = 0;
  print false && (x = 10);
  print true || (x = 20);
  print x;
}
''');
    });
  });

  group('Functions and runtime compatibility', () {
    test('optimizes function bytecode', () {
      final result = engine.optimize('''
Flexx {
  fn value() {
    return 20 * 5;
  }
  print value();
}
''');

      expect(result.report.foldedExpressions, greaterThan(0));

      expect(execute(result.bytecode), [100.0]);
    });

    test('preserves recursive functions', () {
      verifyParity('''
Flexx {
  fn factorial(n) {
    if (n <= 1) {
      return 1;
    }

    return n * factorial(n - 1);
  }

  print factorial(5);
}
''');
    });

    test('preserves collection behaviour', () {
      verifyParity('''
Flexx {
  let values = [1 + 2, 3 * 4, 10 - 5];

  append(values, 2 + 2);

  print values;
}
''');
    });

    test('preserves runtime type errors', () {
      final source = '''
Flexx {
  print true * 2;
}
''';

      final original = engine.compile(source);
      final result = optimizer.optimize(original);

      expect(() => execute(original), throwsA(isA<Exception>()));

      expect(() => execute(result.bytecode), throwsA(isA<Exception>()));
    });
  });

  group('Artifacts and debugger compatibility', () {
    test('preserves artifact execution', () {
      const source = 'Flexx { print 10 + 20; }';

      final artifact = engine.buildOptimized(source);

      final code = engine.load(artifact);

      expect(execute(code), [30.0]);
    });

    test('preserves source locations', () {
      final result = engine.optimize('''
Flexx {
  print 10 + 20;
}
''');

      expect(result.bytecode.locationAt(0)?.line, 2);
    });

    test('preserves distinct source boundaries', () {
      final code = Bytecode(
        instructions: const [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.constant, 1),
          Instruction(OpCode.add),
          Instruction(OpCode.halt),
        ],
        constants: const [10.0, 20.0],
        sourceLocations: const {
          0: SourceLocation(file: 'main.flexx', line: 2),
          1: SourceLocation(file: 'main.flexx', line: 3),
          2: SourceLocation(file: 'main.flexx', line: 3),
        },
      );

      final result = optimizer.optimize(code);

      expect(result.report.foldedExpressions, 0);
    });

    test('optimized bytecode supports debugging', () async {
      final code = engine.optimize('''
Flexx {
  let x = 10 + 20;
  print x;
}
''').bytecode;

      final controller = DebugController();

      final output = <Object?>[];

      var paused = false;

      await VirtualMachine(onPrint: output.add).debugRun(
        code,
        controller: controller,
        onPause: (snapshot) async {
          paused = true;

          expect(snapshot.location?.line, 2);

          controller.resume();
        },
      );

      expect(paused, isTrue);
      expect(output, [30.0]);

      expect(controller.state, DebugState.completed);
    });

    test('optimization does not mutate original bytecode', () {
      final original = engine.compile('Flexx { print 10 + 20; }');

      final instructions = original.instructions.length;

      optimizer.optimize(original);

      expect(original.instructions.length, instructions);
    });
  });
}
